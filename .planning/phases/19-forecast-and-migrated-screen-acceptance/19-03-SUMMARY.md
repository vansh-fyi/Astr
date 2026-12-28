---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "03"
subsystem: ephemeris-qualification
tags: [spike, jpl, earth-orientation, leap-seconds, supply-chain, owner-decision]
status: complete

requires:
  - phase: 11-astronomy-replacement
    provides: JplOperationCoverage.rotationEndUtc, LeapSeconds.verifiedUntil, the Phase 11 qualification ledgers and generator pins
provides:
  - "19-EPHEMERIS-SPIKE.md: evidence, candidate end dates and error bounds for mechanisms A, B and C, with every fetched source pinned by SHA-256"
  - "/tmp/astr-spice-validation: Python 3.14 reference environment from three human-verified offline wheels (not committed)"
  - "19-OWNER-DECISIONS.md: ledger whose first row EPH-MECHANISM is bounded-utc-policy"
affects: [19-09 coverage extension, every later gated task that reads 19-OWNER-DECISIONS.md]

# commits is the plan's own task commits (spike, install, decision). The persisted ledger
# base below is the parent of the first task commit; sequential runs of other plans
# (19-05, 19-10, 19-14) landed between the tasks, so rev-list over that range reads 19
# and is not this plan's count.
commits: 3
plan_head_before: 7d5a1bd5833b6d12c72d912e3f15c8cb5ce938f7
plan_head_after: 10185220304403bffe745eeb2eda5cce2e759f67

actuals:
  tokens: 9000
  tasks: 4
  commits: 3

tech-stack:
  added: [spiceypy 8.2.0, numpy 2.5.4, pyerfa 2.0.1.5 (generator tools in a /tmp venv only, never shipped)]
  patterns:
    - "Supply-chain gate: wheels downloaded to a scratch directory, digests compared by a human to PyPI and the README table, installed with --no-index --no-deps"

key-files:
  created:
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-EPHEMERIS-SPIKE.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md
  modified: []

key-decisions:
  - "D-20 mechanism: owner chose B, a bounded UTC-as-UT1 policy (rotationEndUtc 2027-05-20T00:00:00Z, LeapSeconds.verifiedUntil unchanged 2027-07-01, worst case 13.54 arcsec)."

requirements-completed: []
---

# Phase 19 Plan 03: Ephemeris extension evidence and owner decision Summary

Spike, offline tool install and owner decision for extending the JPL Earth-rotation and time-scale qualification: the owner chose the bounded UTC-as-UT1 policy (B), reaching 2027-05-20, so plan 19-09 can implement it.

## What was done

- **Task 1 (34560330):** `19-EPHEMERIS-SPIKE.md` records the constants-and-tests inventory, Mechanisms A, B and C with candidate end dates, evidence URLs, byte counts, SHA-256 values and error bounds, the failing direction, and the three wheel digests. Its Result line is `Result: extension available: A, B and C`, so keep-current was not offered.
- **Task 2 (owner checkpoint):** the owner approved all three wheel digests against the PyPI version pages and the `scripts/ephemeris/README.md` table. Not auto-approved.
- **Task 3 (f894e579):** the on-disk SHA-256 of each wheel was recomputed and still equalled the approved value. The wheels were installed into `/tmp/astr-spice-validation` (Python 3.14.6) with `--no-index --no-deps`. The smoke command printed `8.2.0 2.5.4 2.0.1.5` and the toolkit tuple `('8.2.0', 'CSPICE_N0067')` equals `EXPECTED_TOOLKIT` in `generate_phase11_topocentric_reference.py`. A Tool install section was appended to the spike file.
- **Task 4 (10185220):** the owner selected `bounded-utc-policy`. `19-OWNER-DECISIONS.md` was created with the table header and first row `EPH-MECHANISM | bounded-utc-policy | 19-03 | 2026-12-28`, citing the spike's Mechanism B evidence and its Result line.

## Spike result in brief

| Mechanism | Candidate rotationEndUtc | Candidate verifiedUntil | Error bound | Note |
| --- | --- | --- | --- | --- |
| A, newest NAIF kernel | 2027-03-25 | 2027-07-01 (unchanged) | measured comparison | Phase 11 pinned kernel withdrawn; replacement named in the plan also 404; kernel must be preserved |
| B, bounded UTC-as-UT1 (chosen) | 2027-05-20 | 2027-07-01 (unchanged) | 13.54 arcsec worst case; published prediction shows at most 4.6 arcsec | rests on the 0.9 s rule, which ends 2027-05-20 with continuous UTC (BIPM Resolution 5); no Bulletin C newer than 72 exists |
| C, A then B | 2027-05-20 | 2027-07-01 (unchanged) | measured to 2027-03-25, then 13.54 arcsec | most work, same reach as B |

D-20 is met for roughly three more months, then reopens: no mechanism carries rotation support past 2027-05-20.

## Owner answers

- Task 2 wheel digests: approved. spiceypy 8.2.0 `f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d`, numpy 2.5.4 `956555e0603a4d38019ae6925711cb9dc43195c076a928accf7ea5d50bddfe53`, pyerfa 2.0.1.5 `be1aeb70390dd03a34faf96749d5cabc58437410b4aab7213c512323932427df`.
- Task 4 mechanism: B, `bounded-utc-policy`.

## Deviations from Plan

None - plan executed as written. The plan named `earth_000101_270301_261203.bpc` as the replacement kernel; the spike found it also withdrawn and recorded the newest kernel (`earth_000101_270325_261227.bpc`) instead, which is the evidence the plan asked the spike to establish rather than a change of approach.

## Requirements

UX-02 is not marked complete. This plan produces evidence and a decision only; plan 19-09 implements the chosen mechanism.

## Verification not run

- Task 4 follow-up of regenerating fixtures or changing constants is out of scope here (plan 19-09). No file under `lib`, `test` or `scripts` was touched.
- The spike's automated heading and Result-line check was run by the Task 1 agent; the Task 3 smoke command was re-run here with the real output above.

## Known Stubs

None.

## Threat Flags

None. Only public fixed hosts were fetched in Task 1, each recorded with URL, byte count and SHA-256; no user or device coordinate left the machine. Task 3 made no network call.

## Self-Check: PASSED
