---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "06"
subsystem: docs
tags: [aerosol, aod550, sky-synthesis, runtime-contracts, notice, attribution, cams, open-meteo]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: aerosol model and vectors (plan 01), air-quality cache and keyed providers (plans 02 and 03), non-blocking AOD in the verdict (plan 04)
provides:
  - docs/astr_sky_synthesis.md version 1.1 with the aerosol model, haze cause, baseline shift, defaults, limits and validation evidence
  - docs/runtime-contracts.md subsection Air quality input (Phase 13), a cache ownership row and an air-quality recovery paragraph
  - docs/next-steps.md no longer says aerosols are ignored, with a Phase 13 note on the moonlight baseline shift
  - NOTICE entry Air quality data (CAMS through Open-Meteo, CC BY 4.0), wording marked a proposal for SHIP-02
  - docs/air-quality-sky-state-plan.md Decisions section and current implementation evidence (on disk only, gitignored and untracked)
affects: [13-10 in-app attribution link and screens, 13-11, SHIP-02, Phase 19]

plan_head_before: 7d02224c16d2d15e666546c1b3a1be5d83405171
plan_head_after: aa2adfd6ce5762f4672534c9d0b4ae3834028646

actuals:
  tokens: 9600
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Docs mirror the website derivation (sky-brightness.mdx) and the reference vectors by key name rather than restating numbers from memory; the moon-up shift is read from the reference vectors and recomputed"
    - "Every non-measurement constant is labelled proposal and every unchecked claim unverified in the visible text"

key-files:
  created: []
  modified:
    - docs/astr_sky_synthesis.md
    - docs/runtime-contracts.md
    - docs/next-steps.md
    - NOTICE
    - docs/air-quality-sky-state-plan.md (on disk only, not staged)

key-decisions:
  - "Docs state AQI is a health index shown for information, display only, never an optical depth or a zone multiplier (D-07, D-10)"
  - "D-01 recorded as US AQI named in full, reversibility costly, European AQI and per-region switching deferred"
  - "The IAC check is described as clear sky only everywhere; no hazy-sky validation is claimed and the haze validation step is recorded as not done"
  - "Copernicus attribution wording in NOTICE is a proposal for SHIP-02 to re-verify (RESEARCH A7); no unverified claim added"
  - "docs/air-quality-sky-state-plan.md is edited on disk and not force-added; tracking it is the owner's call"

requirements-completed: ["AIR-01", "AIR-02", "AIR-03", "AIR-05"]

coverage:
  - id: D1
    description: "The aerosol model (two paths, excess-only stellar loss, r_eq, baseline moved from AOD 0 to 0.05, haze cause, tested range, missing-AOD default, column limit, validation evidence) is specified in the synthesis spec with proposal and unverified labels"
    requirement: AIR-03
    verification:
      - kind: command
        ref: "python3 scripts/test_astr_sky.py (OK, 28 tests); greps for AOD_ref|aerosol_loss_mag|haze, health index, clean-air reference, display only, vector keys, changelog 1.1"
        status: pass
    human_judgment: false
  - id: D2
    description: "The air-quality runtime contract (provenance, cache, 3 h and 12 h proposals, per-hour usability, independent AQI and AOD, keyed Retry, not a GuidanceInput, limits) is written in runtime-contracts.md"
    requirement: AIR-02
    verification:
      - kind: command
        ref: "grep -c 'Air quality input (Phase 13)' docs/runtime-contracts.md (2); greps for cams_global, USAQI, Phase 19, InputRecoveryController deferred (OQ8)"
        status: pass
    human_judgment: false
  - id: D3
    description: "NOTICE credits CAMS through Open-Meteo.com under CC BY 4.0 with the link and marks the Copernicus wording a proposal"
    requirement: AIR-05
    verification:
      - kind: command
        ref: "grep -c -E 'Copernicus|CAMS' NOTICE (2); CC BY 4.0, open-meteo.com and the word proposal present"
        status: pass
    human_judgment: false
  - id: D4
    description: "Whether the docs read as accurate science to the owner, whether the Copernicus attribution sentence is sufficient, and whether the 3 h and 12 h constants, the 0.05 default, the haze rule and the 0.5 tested range are accepted"
    verification: []
    human_judgment: true
    rationale: "Proposals and an unverified attribution sentence need owner confirmation and SHIP-02; no command can establish them"

duration: 5min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 06: Aerosol specification, air-quality contract and attribution Summary

**The sky synthesis spec (now 1.1) specifies the two-path aerosol model with its explicit baseline shift, haze cause, defaults, limits and clear-sky-only validation; the runtime contracts record the air-quality input and its limits; NOTICE credits CAMS through Open-Meteo with the wording flagged for SHIP-02.**

## Performance

- **Duration:** about 5 min
- **Started:** 2026-12-08T16:17:59Z
- **Completed:** 2026-12-08T16:20:36Z (code and docs), summary after
- **Tasks:** 2
- **Files:** 4 tracked files modified in 2 commits (docs/astr_sky_synthesis.md, docs/runtime-contracts.md, docs/next-steps.md, NOTICE) plus the owner plan on disk

## Accomplishments

- **Synthesis spec 1.1 (Task 1).** Section 3 names the aerosol input and says US AQI is display only. Section 5 became "Extinction and aerosols": the unchanged `k_V`, the two paths of D-06, the excess-only stellar loss with AOD_ref 0.05 as a proposal and why (the zone and the NELM fit already include a reference atmosphere), `SQM_eff` not dimmed, the NELM inversion and `r_eq` as bookkeeping, the baseline shift, the non-monotone Moon response, the haze cause, the 0.5 tested range (proposal, unverified), the missing-AOD default as a clean-air reference and optimistic bound with partial disclosure, the column-AOD limit, and AQI display only. Section 7 says usable and utility use the haze-reduced `NELM_eff`; section 8 adds the haze row and `haze_loss`; sections 13, 14 and 15 carry limits, the evidence by key name (`iac_check` clear sky only, `aerosol_loss_mag`, `aerosol_moon_sensitivity` and the rest) and changelog 1.1 (2026-12-08).
- **Moonlight baseline shift with values.** Plan 04's summary names no numbers, so they were read from the reference vectors (`aerosol_moon_sensitivity`, AOD 0 against 0.05) and recomputed with `scripts/astr_sky.py`: reference `k_V` 0.122 becomes 0.176 at sea level; scattered moonlight in natural units goes 45.2 to 60.6 (full Moon, zenith angle 20 degrees), 20.1 to 26.3 (50), 12.6 to 15.7 (70), 9.84 to 11.5 (80) and 1.83 to 2.39 (half Moon, 50), costing 0.11 to 0.27 mag of limiting magnitude at an `r = 0.1` site. The Moon-down baseline does not move. The same values are in the spec table and the next-steps note.
- **Runtime contract (Task 2).** New subsection "Air quality input (Phase 13)" after Guidance eligibility: provenance (`open-meteo-air-quality`, `cams_global` pinned and why, `USAQI` and the empty-string AOD unit, returned latitude and longitude as grid identity, quarter-hour marks), window and bounded storage, 3 h refresh and 12 h stale as proposals, per-hour usability with no borrowing, independent AQI and AOD, the keyed input and Retry semantics, that air quality is not a `GuidanceInput` and never withholds the verdict, the first-fetch interim verdict on the default, and the limits (Phase 19, OQ7; `InputRecoveryController` deferred, OQ8; column AOD). One row in "Cache ownership" and one paragraph in "Updates and recovery" point to it. Live provider calls are said not to belong in routine tests.
- **Next-steps and NOTICE.** The known-problems bullet no longer lists aerosols as ignored; B2's last sentence says aerosol data is wired and the default disclosed; a Phase 13 note records the baseline shift. NOTICE has the "Air quality data" entry after Weather data, with CC BY 4.0, both links, Open-Meteo terms, the in-app link statement, non-commercial use and the explicit proposal label on the Copernicus wording.
- **Owner plan.** `docs/air-quality-sky-state-plan.md` now has a "Decisions" section (D-01 costly, D-04 and D-05, D-06, D-07 and D-10, D-08, D-09, open proposals and recorded limits) and updated current implementation evidence; the owner clarification paragraph is untouched. It is gitignored (`.gitignore:91 docs/*`) and untracked, was edited on disk only, and was not force-added.

## Task Commits

1. **Task 1: aerosol model in the synthesis spec** - `f2c9203` (docs); the owner plan was edited on disk and not staged
2. **Task 2: runtime contract, next-steps and NOTICE** - `aa2adfd` (docs)

## Deviations from Plan

**1. [Procedural] Two commits instead of one app commit.** The plan's last line asks for one root commit; the dispatcher requires a commit per task, as in plans 01 to 04.

**2. [Plan wording] Baseline-shift values taken from the reference, not from plan 04.** The plan says to read them from plan 04's summary and the reference. Plan 04 records that nothing moved but gives no old and new values, so they were computed from the vectors file and the Python reference (see above), not typed from memory.

**3. [Observation] One unrelated commit landed in the window.** `e23fc0b` (constellation artwork) is the owner's, made between my two commits. `git rev-list --count 7d02224..HEAD` is 3; this plan owns 2 (`f2c9203`, `aa2adfd`), so `commits: 2`. Unrelated uncommitted edits to `lib/features/sky_map/sky_map_painter.dart` and its test were present and not touched.

**Total deviations:** 3 (procedural or wording). **Impact:** none on scope or content.

## Issues Encountered

- The spec's "window share" interaction (a part-night haze can improve the displayed state by shortening the window, flagged in plans 01 and 04) is recorded as a known limit and an open owner question; no behaviour was changed, as this is a documentation plan.
- Section 7 gives `NELM_eff` as already including the haze loss; section 5 notes that section 2 defines it before the loss, so the usable and utility formulas stay textually unchanged and do not subtract the loss twice.

## Verification Run

- `python3 scripts/test_astr_sky.py` - run twice (before the Task 1 commit and before the Task 2 commit), OK, 28 tests.
- `grep -c -E 'AOD_ref|aerosol_loss_mag|haze' docs/astr_sky_synthesis.md` - run, 22. `grep -c 'health index'` - run, 2. Also run and passing: clean-air reference, display only (3), the 1.1 changelog line, the three vector keys (3 each), no sentence claiming hazy-sky validation (the three mentions say there is none), D-01, D-06 and D-07 in the owner plan.
- `grep -c 'Air quality input (Phase 13)' docs/runtime-contracts.md` - run, 2. `grep -c -E 'Copernicus|CAMS' NOTICE` - run, 2. `grep -c -i 'ignores moon, aerosols' docs/next-steps.md` - run, 0 (the passing outcome).
- `git status` - run: `docs/air-quality-sky-state-plan.md` is ignored by `.gitignore:91` and untracked, not staged; `.planning` and the root `CLAUDE.md` were not staged.
- The website build and `flutter test` were not run: no code or website file changed in this plan.
- No live Open-Meteo, CAMS or Worker call was made. The statements about the Copernicus attribution sentence, the IAC page's wording about AOD and extinction (mirrored from the website page written in plan 05) and the fit's extinction range were not re-checked against a primary source and are marked unverified or proposal where they appear.

## For the owner

- Whether to track `docs/air-quality-sky-state-plan.md` (it is ignored and not force-added here).
- Confirm or change the proposals: AOD_ref and default 0.05, the haze rule, the 0.5 tested range, 3 h refresh, 12 h stale, the `cams_global` pin; SHIP-02 should re-verify the Copernicus wording.
- Plan 10 builds the in-app attribution link that NOTICE says is shown beside displayed data; NOTICE states it as the intended behaviour, so SHIP-02 should confirm it exists.

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-13-14 mitigated: NOTICE entry with CC BY 4.0 and the link, in-app link left to plan 10, wording flagged for SHIP-02. T-13-15 mitigated: proposal and unverified labels, clean-air reference wording, the IAC check stated clear-sky only. T-13-SC: no package added.

## Next Phase Readiness

The documentation, contract and attribution agree with the code and vectors of plans 01 to 04. Plans 10 and 11 can cite the contract section by name; the hero haze label and the partial disclosure wording remain with plan 10.

## Self-Check: PASSED

- Modified files exist on disk: docs/astr_sky_synthesis.md, docs/runtime-contracts.md, docs/next-steps.md, NOTICE, docs/air-quality-sky-state-plan.md (FOUND, the last untracked and ignored by design).
- Commits `f2c9203` and `aa2adfd` are ancestors of HEAD; the plan's measured count from `7d02224` is 2 once the owner's `e23fc0b` is excluded.
- Task acceptance criteria re-run and passing as listed under Verification Run.
