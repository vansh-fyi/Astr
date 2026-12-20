---
phase: 17-iss-tracking-in-objects
plan: "07"
subsystem: testing
tags: [iss, sgp4, oem, teme, eme2000, cspice, erfa, hermite, orbit-age, d-02]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: "17-01 preregistered rules, validators, first element set and NASA release in the git-ignored cache"
provides:
  - "Dart replay of the app SGP4 propagator for one ISS element set (scripts/ephemeris/validate_iss_orbit.dart)"
  - "compare --report and --require-qualified: frame control, SGP4 replay against CSPICE evsgp4, interpolation control, manoeuvre reading, the preregistered window rule, one JSON verdict"
  - "First comparison on the held data, recorded without live values in docs/iss-orbit-qualification.md section 7: blocked"
affects: [17-08, 17-09, 17-10, iss-orbit-age-limit]

estimate:
  tokens: 18000
  raw_tokens: 18000
  tasks: 3
  confidence: low
actuals:
  tokens: 10500  # chars/4 over the 42002-byte diff of commit 68e7365
  tasks: 1
  commits: 1
plan_head_before: c0b6ee6e5349512766653b44ac45fb2b60052d70
plan_head_after: 68e7365cd496a9cd07294e63756b81ebcf26eda5

tech-stack:
  added: []
  patterns:
    - "TEME to EME2000 checked by two separate routes (ERFA matrices; CSPICE parameterized dynamic frames with the equation of the equinoxes rebuilt from CSPICE's nutation matrix); neither needs Earth orientation"
    - "A verdict is blocked, pending or qualified; a report exits 0 for any well-formed verdict and a gate command exits 1 unless qualified"

key-files:
  created:
    - scripts/ephemeris/validate_iss_orbit.dart
  modified:
    - scripts/ephemeris/qualify_iss_orbit.py
    - docs/iss-orbit-qualification.md

key-decisions:
  - "Task 2 (checkpoint) resolved as HOLD by the owner's standing instruction. No limit is assumed and ISS predictions stay unavailable. This is not authorisation for enable-iss-only."
  - "Task 3 not run: its precondition (a recorded passing comparison and ISS-only authorisation) is unmet."
  - "Interpolation uses a degree-7 Hermite polynomial through four native states; the 0.1 km limit is unchanged. A first cubic attempt missed it and was replaced, openly recorded."
  - "Live-derived numbers (differences, element values) stay out of committed files; the doc records pass/fail, reasons and due dates only."

requirements-completed: []  # ISS-02 and ISS-04 are NOT complete: the orbit age gate is blocked and unresolved

coverage:
  - id: D1
    description: "App SGP4 replayed through two independent frame routes and compared with CSPICE evsgp4 on the held ISS element set"
    requirement: ISS-04
    verification:
      - kind: other
        ref: "venv python -I scripts/ephemeris/qualify_iss_orbit.py compare --report (frame routes, evsgp4 replay and interpolation controls all pass)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Matched window measurement and enabling of an ISS-only age limit"
    requirement: ISS-04
    verification:
      - kind: other
        ref: "python3 scripts/ephemeris/qualify_iss_orbit.py compare --require-qualified (exit 1, verdict blocked)"
        status: fail
    human_judgment: true
    rationale: "Blocked on D-02: no bound on the reference uncertainty, one of three element sets, and the held set exceeds the limit inside the shortest window. The owner must decide the path."

duration: not measured
completed: 2026-12-20
status: halted
---

# Phase 17 Plan 07: Matched ISS orbit comparison Summary

**The comparison now runs end to end (Dart SGP4 replay, two agreeing frame routes, CSPICE and interpolation controls) and returns blocked: no bound on the NASA reference's uncertainty, 1 of 3 element sets, and the held set already exceeds the 0.25 degree limit inside the 1-day window with zero uncertainty. Plan halted at the Task 2 decision, recorded as HOLD.**

## Status

`halted`. Task 1 is done and committed. Task 2 is recorded as **hold**. Task 3 was not run. Requirements ISS-02 and ISS-04 are not marked complete, and 17-07 is left unchecked in ROADMAP.md. Plan 17-08 lists 17-07 in `depends_on` (and 17-09 and 17-10 depend on 17-08), so they are blocked until it is resolved and re-summarized as complete.

## Task Commits

1. **Task 1 (tracer): compare one bounded arc, measure the age windows** - `68e7365` (feat)
2. **Task 2 (checkpoint:decision): hold** - no commit. Standing instruction from the owner, who was told in advance that this checkpoint would be taken as hold.
3. **Task 3: not run.** Precondition unmet.

## What Was Built

- `scripts/ephemeris/validate_iss_orbit.dart`: reads a local request (element set, offsets from the epoch), runs `Sgp4Propagator`, writes TEME states or the failure name. No network, no committed output.
- `scripts/ephemeris/qualify_iss_orbit.py compare`:
  - TEME to EME2000 by an ERFA route (`eqeq94`, `nutm80`, `pmat76`) and by a separate CSPICE route (parameterized dynamic frames, IAU 1976/1980); the control asserts agreement within the preregistered 0.01 km.
  - App SGP4 against CSPICE `evsgp4` on the held element set (Phase 16 limits 0.01 km, 1e-5 km/s).
  - Withheld-sample interpolation control (0.1 km), degree-7 Hermite through four native states.
  - Manoeuvre reading (a manoeuvre comment must carry a UTC time or the release is blocked; segment starts after the first count as manoeuvres).
  - The preregistered rule: both signed sides, native samples, candidate windows 1, 2, 3, 5, 7, 10, 14 days, worst-sample bound including `U`, three distinct element dates. Missing bins and duplicate epochs do not count.
  - Verdict `qualified | blocked | pending`, `--report` (exit 0 for any well-formed verdict, 1 for a failed tool or altered or missing input) and `--require-qualified` (exit 1 unless a passing window is recorded). `--reference-uncertainty-km` with `--uncertainty-source` is how the owner supplies a bound.
  - Self-test: 76 checks with plain `python3`, 77 with the pinned wheels. It includes the short-pass/long-fail control (the shorter window is chosen), empty-cache verdict shape, exit codes and the frame-route control.

## Checks Run

| Check | Result |
| --- | --- |
| `flutter analyze scripts/ephemeris/validate_iss_orbit.dart` | No issues |
| `python3 scripts/ephemeris/qualify_iss_orbit.py self-test` | exit 0, 76 checks (frame-route check skipped, wheels absent from system Python) |
| Same under a scratch venv of the pinned wheels (digests verified against the README table, installed `--no-index --no-deps`) | exit 0, 77 checks including the frame-route control |
| `python3 scripts/ephemeris/qualify_iss_orbit.py compare --report` | exit 0, verdict blocked; frame and replay checks not run without wheels (stated in the output) |
| Venv `compare --report` | exit 0, verdict blocked; frame routes agree, app SGP4 matches `evsgp4`, interpolation within 0.1 km |
| `compare --require-qualified` | exit 1, as required while blocked |
| `check_observing_reference_inputs.py --check-ledger` | ok, 26 inputs |
| Scan of the committed diff for element values and the element-set digest | none found |

Not run, and not needed: Flutter satellite tests and website checks (no Dart app code, component, API page, or manifest source copy changed; `satellite_observing.dart` is untouched). Affected specification: `docs/iss-orbit-qualification.md` (commands, interpolation and frame notes, open gates, new section 7). No visual surface changed.

## Provenance and Local Evidence

Inputs are the two files of 17-01 in `data/reference-cache/` (git-ignored; no new request was made): the CelesTrak element set fetched 2026-12-20T16:42:26Z (sha256 `6263ee5c...`) and the NASA release fetched 2026-12-20T16:42:50Z (sha256 `ffc7214b...`). No provider was contacted, no Astr endpoint was called.

## What the Comparison Could and Could Not Show

Could show: the machinery is sound (frame routes agree to far better than 0.01 km, the app's SGP4 matches CSPICE, interpolation holds), so a block is a block of the reference or the rule, not of the tooling. The error of the held element set against the NASA ephemeris is small before its epoch and grows after it; inside the 1-day window the worst counting sample is over 0.25 degrees even with the uncertainty set to zero. With a perigee near 410 km, 0.25 degrees is under 2 km, which a mean-element forecast of the ISS misses within a day. The rule needs every element set to pass, so more captures cannot rescue the window.

Could not show: any window above 1 day (the release starts 2026-12-18T12:00 and both sides must be covered), whether other element sets behave the same, manoeuvre effects (the release lists none, so its real comment format is still unseen), and the true error of the reference (no covariance or stated accuracy is held, so `U` is unbounded).

## Deviations from Plan

**1. [Rule 1 - Bug] First interpolation method failed its own control**
- **Found during:** Task 1, first real run
- **Issue:** a cubic through two neighbours at the native 4-minute step reproduced withheld samples only to roughly 1.5 km, over the 0.1 km limit, on smooth stretches.
- **Fix:** a degree-7 Hermite polynomial through four native states (the method was never preregistered, the limit was untouched). It reproduces them to about 1 m.
- **Files:** `scripts/ephemeris/qualify_iss_orbit.py` (commit `68e7365`)

**2. [Rule 3 - Blocking] The preregistered frame-control wording does not fit the route**
- **Issue:** section 3 says the control runs at instants inside the Earth kernel's coverage with the same Earth orientation both sides. TEME to EME2000 uses no Earth rotation, and the held Earth kernel ends 2026-08-06, before the arc.
- **Fix:** the control runs over the held arc; neither route reads Earth orientation, so the condition holds trivially. The 0.01 km limit is unchanged. Written into section 3 of the doc as a note, not an edit of the rule.
- **Commit:** `68e7365`

**3. [Rule 2 - Missing functionality] Added `--require-qualified` and the owner-supplied bound flags**
- The plan names `--require-qualified`; the way an owner supplies `U` once it exists was not specified, and reading it from the files automatically would break the "stated by NASA or flight-dynamics evidence" rule.

**4. Scratch environment.** The pinned wheels were installed from the local digest-verified copies into a scratch venv outside the repository (no registry access, no new package). The system Python has no wheels, so the plan's own verify command runs the frame checks as "not run" and says so.

**Total deviations:** 3 auto-fixed plus one environment note. **Impact:** none on the rules or thresholds; no rule or limit was changed after a residual was seen.

## Issues Encountered

- `docs/*` is git-ignored; the doc was added with `git add -f` as before.
- The executor guard reports `main` as protected. Commits were made on `main` as directed. Nothing was pushed.
- An earlier run of this executor stopped on a usage limit before writing anything; this run started from a clean tree.

## Open Gates (none removed)

| Gate | State |
| --- | --- |
| D-02: bound on the NASA reference uncertainty `U` | Open. Held release has no covariance or stated accuracy |
| D-02: no eligible window passes | Open. Held set exceeds the limit inside the 1-day window before `U` is added |
| Element sets on three dates | 1 of 3 |
| Windows above 1 day | Need more captures and later reference coverage |
| Manoeuvre comment format | Unseen (none listed) |
| ISS-only entry under the two-object class rule | Not decided; hold recorded |
| Satellite classes and the near-Earth two-object rule | Unchanged and unqualified |
| Plan 17-07 Task 3, plans 17-08 to 17-10, requirements ISS-02, ISS-04 | Not started or not complete |

## How to Resume

1. Hand-run the captures of `docs/iss-orbit-qualification.md` section 5: `capture --oem-only` from 2026-12-21T16:43Z, `capture` from 2026-12-23T16:43Z and again 72 hours later. Follow each with `inventory`.
2. Get a bound on `U`: ask NASA/JSC TOPO for an accuracy or covariance of the OEM states, or find flight-dynamics evidence. Pass it as `compare --report --reference-uncertainty-km K --uncertainty-source "..."`.
3. Owner decision (D-02), with the evidence above: keep the 0.25 degree bar and accept that the ISS may have no window, change the rule in writing before the next score is read, or withhold launch predictions and close ISS-04 as not offered.
4. Run `compare --report` (venv interpreter with the pinned wheels), then `compare --require-qualified`.
5. Only with a recorded pass and the owner's ISS-only authorisation: run Task 3 and re-summarize this plan as `status: complete`. Until then, 17-08 to 17-10 stay blocked.

## Next Phase Readiness

Blocked at 17-07 pending the owner. Nothing in the app changed.

---
*Phase: 17-iss-tracking-in-objects*
*Halted: 2026-12-20*

## Self-Check: PASSED

`scripts/ephemeris/validate_iss_orbit.dart` found; the commit `68e7365` is an ancestor of HEAD and holds the script, the Dart file and the doc (checked with `git merge-base --is-ancestor` and `git show --stat`).
