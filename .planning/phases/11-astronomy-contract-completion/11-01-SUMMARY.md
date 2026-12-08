---
phase: 11-astronomy-contract-completion
plan: '01'
subsystem: astronomy
tags: [de442s, cspice, wgs84, iers, ephemeris]
requires:
  - phase: 10-current-baseline-and-runtime-consistency
    provides: Active bundled JPL engine and existing astronomy regression tests
provides:
  - Independently generated position fixtures and separate measured and forecast comparisons
  - Candidate point-direction coverage, height and time-domain acceptance criteria
affects: [11-03, 11-08, 11-13]
actuals:
  tokens: 100204
  tasks: 2
  commits: 3
commits: 3
plan_head_before: befd382ce4bd4daf679749c474593d61dec0ec80
plan_head_after: a64927d4d06f4d5eec0e5a310dfa76acd21b0f57
tech-stack:
  added: []
  patterns: [digest-pinned offline reference generation, measured and predicted result groups]
key-files:
  created:
    - scripts/ephemeris/generate_phase11_topocentric_reference.py
    - scripts/ephemeris/validate_phase11_topocentric.dart
    - test/fixtures/ephemeris/phase11_topocentric_reference.json
    - test/fixtures/ephemeris/phase11_iers_ut1.json
    - docs/data/astronomy-phase-11-qualification.json
  modified:
    - test/features/astronomy/data/jpl_astro_engine_test.dart
    - scripts/ephemeris/README.md
    - docs/astronomy-replacement.md
    - website/content/planets-sky.mdx
key-decisions:
  - Candidate point-direction support spans 2000-01-01 through 2027-02-26 UTC inclusive, bounded separately from UTC–TAI and kernel segment coverage.
  - The qualified 0 m WGS84 model assumes a ground site between −600 and +10,000 m. Its direction comparison uses a 25 arcsecond limit. Events require separate qualification.
requirements-completed: [AST-01, AST-02]
coverage:
  - id: D1
    description: The actual bundled JPL adapter reproduces all ten supported target directions within the position budget.
    requirement: AST-02
    verification:
      - kind: integration
        ref: test/features/astronomy/data/jpl_astro_engine_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: The offline reference distinguishes measured rotation, forecast rotation, verified height and the 0 m fallback.
    requirement: AST-01
    verification:
      - kind: integration
        ref: dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json
        status: pass
    human_judgment: false
duration: 13min active, with an overnight interruption
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 01 · Position qualification

The bundled JPL adapter passed all 720 CSPICE comparisons across ten target IDs, nine sites and eight epochs. With measured Earth orientation the maximum direction differences were 0.4281″ with IERS UT1 and the reference height, 8.8390″ with UTC and the reference height, and 9.9868″ with UTC and 0 m. The separately reported future cases used forecasts, with corresponding maxima of 0.4350″, 2.6206″ and 4.0015″. Both implementations used the same DE442s input. These comparisons establish independent geometry evidence and a candidate input policy for the next plan.

## Execution and commits

Started 2026-12-02T15:44:15Z and closed on 2026-12-03T03:37:55Z after about 13 minutes of active execution. An interrupted run resumed for closeout. Both tasks are complete across nine changed paths.

1. Moon tracer, `357f165`.
2. Position matrix, archive, ledger and application-facing documentation, `906981b`. Website science page, `a64927d`.

Planning metadata stays local because `commit_docs` is disabled.

## Task Commits

1. **Task 1: Moon tracer** — `357f165`
2. **Task 2: Position matrix, archive, ledger and website science page** — `906981b`, `a64927d`

## Verification

- Checked all three fixed Python wheel digests against official PyPI metadata. Ran Python 3.14.6 and SpiceyPy 8.2.0 with CSPICE N0067.
- Generated both the tracer and the matrix twice and confirmed byte equality. Verified each archived Bulletin A row against the exact complete 2026-11-26 USNO publication. Reproduced the matrix offline using the committed archive. Deliberately supplied a wrong source and confirmed rejection. Validated the bundled 32,701,440-byte DE442s hash, both the reception and emission limits, and the unchanged no-Swiss boundary.
- The tracer passed a 0.3103″ Moon comparison through the normal adapter. The initial focused suite passed 10 tests. The expanded Dart comparison passed 720 cases, the focused Flutter suite passed 13 tests, scoped Flutter analysis had zero findings and the full Flutter suite passed 1,516 tests with 12 skips and zero failures.
- Synced 91 website sources. TypeScript, ESLint, webpack, Turbopack, static consistency and production HTTP passed. Chrome console and production server logs were clean. Turbopack reported one pre-existing dynamic filesystem tracing warning in `website/src/lib/web-source.ts`. The real-repository consistency check verified all 91 source copies and the Git-dependent checks. `git diff --check` passed.
- Captured and reviewed the updated science section at 1,230 × 900 and 390 × 860. The responsive table is readable and the browser check found no horizontal overflow. Screenshots are `/tmp/astr-phase11-position-desktop.png` and `/tmp/astr-phase11-position-narrow.png`.
- Physical-device release checks did not run. They are assigned to Phase 20. The verified-height app route, qualified event topology and whole-interval boundaries belong to later Phase 11 plans.

## Deviations

Added the small `phase11_iers_ut1.json` archive so clean offline regeneration does not depend on a mutable endpoint. The original IERS snapshot was unavailable, so the old fixture remains historical. The new reference uses the dated NAIF orientation kernel from 2026-12-01 and the 2026-11-26 IERS series from USNO. The new ledger records the exact source and comparison scope. The original dated NAIF kernel was also recovered and matched its historical digest.

## Self-Check: PASSED

All nine deliverable paths exist and all three task commits are reachable from the active branch.
