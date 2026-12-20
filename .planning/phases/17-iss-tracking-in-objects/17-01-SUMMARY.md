---
phase: 17-iss-tracking-in-objects
plan: "01"
subsystem: testing
tags: [iss, sgp4, oem, celestrak, nasa-topo, preregistration, rights-ledger, python]

requires:
  - phase: 16-per-family-observing-support
    provides: predeclared satellite thresholds and limit rules, input ledger and its checker, reference cache conventions
provides:
  - "Standard-library validator for the CelesTrak ISS element set and the NASA ISS OEM"
  - "Preregistered ISS element-age comparison rules (docs/iss-orbit-qualification.md)"
  - "capture and inventory subcommands with a one-request, no-retry, stop-on-non-200 rule"
  - "First dated element set and NASA release, held in the git-ignored cache"
affects: [17-07, 17-10, iss-orbit-age-limit]

estimate:
  tokens: 14000
actuals:
  tokens: 15751
  tasks: 2
  commits: 2
plan_head_before: 8f335033fe27d7a01fe071b3c2d8808119bf8f07
plan_head_after: f622a35633c8f80135444534c4edcf763096ce4f

tech-stack:
  added: []
  patterns:
    - "Held bytes are judged by the current checks, so a corrected check needs no new provider request"

key-files:
  created:
    - scripts/ephemeris/qualify_iss_orbit.py
    - docs/iss-orbit-qualification.md
  modified:
    - docs/observing-reference-inputs.md
    - scripts/ephemeris/check_observing_reference_inputs.py

key-decisions:
  - "ISS reference uncertainty U comes only from a NASA accuracy or covariance statement or other flight-dynamics evidence; overlap between releases is a diagnostic only; with no bound nothing qualifies"
  - "A release is used up to 72 h ahead of its creation; a side of a window is covered only with no gap over 8 minutes; at least three element sets must cover a window"
  - "Samples separated from the element epoch by a listed manoeuvre are reported and do not count"
  - "nasa-iss-oem is local_reference only; runtime_input is declined"

patterns-established:
  - "A live capture runs through a script that reads the ledger disposition before sending anything"

requirements-completed: []  # ISS-04 spans later plans; only phase verification closes it

coverage:
  - id: D1
    description: "GP and OEM validation and the scoring rule, on synthetic bytes, with refusals for identity, truncation, frame, time system, units and digest"
    requirement: ISS-04
    verification:
      - kind: unit
        ref: "python3 scripts/ephemeris/qualify_iss_orbit.py self-test (59 checks)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Preregistered comparison rules committed before any capture (commit d076d39)"
    requirement: ISS-04
    verification: []
    human_judgment: true
    rationale: "Whether the lead, gap, manoeuvre, interpolation and frame choices are scientifically right is a judgement no test makes"
  - id: D3
    description: "Ledger rows for the two ISS sources with their terms and pins"
    requirement: ISS-04
    verification:
      - kind: other
        ref: "check_observing_reference_inputs.py --check-ledger and --self-test"
        status: pass
    human_judgment: true
    rationale: "The checker proves the rows are consistent, not that the terms were read correctly"
  - id: D4
    description: "First dated element set and NASA release held locally, with later due dates recorded"
    requirement: ISS-04
    verification:
      - kind: other
        ref: "python3 scripts/ephemeris/qualify_iss_orbit.py inventory (needs-capture, 1 of 3 element sets)"
        status: pass
    human_judgment: false

duration: 10min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 01: ISS orbit evidence campaign Summary

**The ISS comparison rules are fixed, and the first CelesTrak element set and NASA ephemeris are held locally. Nothing is qualified: two more element dates and a bound on the NASA reference's uncertainty are missing.**

## Performance

- **Duration:** about 10 min
- **Started:** 2026-12-20T16:34Z
- **Completed:** 2026-12-20T16:44Z
- **Tasks:** 2 of 2
- **Files changed:** 4

## Task Commits

1. **Task 1 (tracer): validation and preregistration** - `d076d39` (feat)
2. **Task 2: dated capture and due dates** - `f622a35` (feat)

Tracer gate: the self-test was re-run after the commit step's checks and passed (end-of-phase mode, automated verify only), so execution continued without a checkpoint. Planning documents are left uncommitted for the orchestrator.

## Provenance

| Fetched (UTC) | URL | HTTP | SHA-256 |
| --- | --- | --- | --- |
| 2026-12-20T16:42:26Z | `https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV` | 200 | `6263ee5c168943db27b6d01eafb08f46065c1f18d01557a94d8d0ff9c4222496` |
| 2026-12-20T16:42:50Z | `https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt` | 200 | `ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183` |

Terms pages, all with `User-Agent: Astr/1.0.0`:

| Page | Result |
| --- | --- |
| `https://www.nasa.gov/spot-the-station/` | 200, 2026-12-20T16:35:51Z |
| `https://data.nasa.gov/dataset/iss-coords-2022-02-13` | no answer in 60 s; not retried; archive terms unread |
| `https://www.nasa.gov/nasa-brand-center/images-and-media/` | 200, 2026-12-20T16:36:51Z |
| `https://celestrak.org/usage-policy.php` | not requested; read from the cached copy of 2026-12-19T15:29Z (updated 2026-11-16) |

## Checks Run

All passed unless stated, after the last code change.

| Check | Result |
| --- | --- |
| `qualify_iss_orbit.py self-test` | exit 0, 59 checks |
| `qualify_iss_orbit.py inventory` | exit 0, `needs-capture` |
| `qualify_iss_orbit.py compare --report` | exit 0, `pending` (no comparison exists) |
| `check_observing_reference_inputs.py --check-ledger` / `--self-test` | exit 0, 26 inputs |
| `check_observing_family_acceptance.py --self-test` | exit 0 |
| `check_observing_family_acceptance.py --check` | exit 1 as before this plan (two satellite families blocked); output identical |
| Scan of the plan's tracked changes for element values and OEM state values | none found |

Not run: Flutter analysis and tests, website checks (no Dart, website or visual file changed). No Dart file, component or API page, or manifest source copy is affected. The affected specifications are the two docs above.

## Open Gates

- **Reference uncertainty (likely D-02, owner).** The held NASA release has no covariance block and states no accuracy. Under the preregistered rule nothing can qualify until a bound exists. Raising this now, before the capture dates pass, is advisable.
- **Element sets:** 1 of 3 held.
- **Longer windows need more than three dates.** The first element set reaches the 1-day window only. A W-day window needs three element sets with epochs at least W days after 2026-12-18T12:00 (the start of the earliest release held).
- **Manoeuvres:** the held release lists none, so the comment format is unseen; coverage does not yet exclude them (17-07).
- **Frame transform, CSPICE control, SGP4 states and the real comparison:** plan 17-07.
- **ISS-only entry under the two-object class rule:** owner, plan 17-07.

## Due Dates (manual, nothing scheduled)

From the repository root, then `python3 scripts/ephemeris/qualify_iss_orbit.py inventory`:

| When | Command |
| --- | --- |
| 2026-12-22 (earliest 2026-12-21T16:43Z), then at least every second day | `python3 scripts/ephemeris/qualify_iss_orbit.py capture --oem-only` |
| 2026-12-24 (earliest 2026-12-23T16:43Z) | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |
| 2026-12-28 (at least 72 h after the second) | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |

## Decisions Made

See `key-decisions`. The thresholds of Phase 16 are unchanged. The lead, gap, manoeuvre, interpolation (0.1 km) and frame-control (0.01 km) rules were chosen here; no score has been computed, so the owner can still revise them openly. The manoeuvre exclusion makes passing easier than a literal "every sample" reading and is the one most worth reviewing.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] The GP check expected the NASA spelling of the designator**
- **Found during:** Task 2, the first capture
- **Issue:** CelesTrak writes `1998-067A`; the parser required `1998-067-A`, refused the good answer and ended the run before the NASA request.
- **Fix:** corrected the check and the synthetic row; inventory now judges held bytes with the current checks. The element set was not requested again. The NASA file was then fetched with `--oem-only`, its first request.
- **Files modified:** `scripts/ephemeris/qualify_iss_orbit.py` (commit `f622a35`)

**2. [Rule 2 - Missing functionality] Added a `capture` subcommand**
- **Issue:** the plan lists `self-test`, `inventory` and `compare`. Hand-run `curl` calls would not enforce the no-retry, stop and spacing rules or record the ledger entry, and the owner must repeat the capture later.
- **Commit:** `f622a35`

**3. [Rule 3 - Blocking] The ledger checker accepted Phase 16 plan numbers only**
- **Fix:** accepts `17-01` to `17-10` and requires the two new roles. `check_observing_reference_inputs.py` is outside `files_modified`.
- **Commit:** `f622a35`

**Total deviations:** 3 auto-fixed.

## Issues Encountered

- `docs/*` is git-ignored. The new qualification document was added with `git add -f`, as the other tracked qualification documents are.
- The executor guard reports `main` as protected. Commits were made on `main` because the dispatch directed it. Nothing was pushed.
- The NASA page calls positions "kilometers per second". The file is checked as kilometres and passes the radius and speed bounds.

## Known Stubs

| File | Stub | Resolved by |
| --- | --- | --- |
| `scripts/ephemeris/qualify_iss_orbit.py`, `compare` | Prints a fixed `pending` verdict. The scoring rule exists and is tested; no real states are fed to it. | 17-07 |

## User Setup Required

None. The later captures are manual runs of the commands above.

## Next Phase Readiness

17-07 can read the cache ledger and extend `compare`. It stays gated on the capture dates and on a bound for `U`.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

The four files and both commits were found.
