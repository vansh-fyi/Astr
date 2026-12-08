---
phase: 11-astronomy-contract-completion
plan: '02'
subsystem: astronomy
tags: [horizon, rise-set, cspice, de442s, polar]
requires:
  - phase: 10-current-baseline-and-runtime-consistency
    provides: Bundled JPL and existing observing-night contracts
provides:
  - Bounded horizon search with ordered certified crossings and unresolved spans
  - Independently generated crossing fixtures and per-class timing evidence
affects: [11-03, 11-07, 11-13, 11-14]
actuals:
  tokens: 37609
  tasks: 2
  commits: 3
commits: 3
plan_head_before: a64927d4d06f4d5eec0e5a310dfa76acd21b0f57
plan_head_after: 428b3d62acc5d30b7f6d3e9e270f02833a0b29f9
tech-stack:
  added: []
  patterns: [bounded residual search, offline extrema reference, half-open event membership]
key-files:
  created:
    - scripts/ephemeris/generate_phase11_event_reference.py
    - scripts/ephemeris/validate_phase11_events.dart
    - test/fixtures/ephemeris/phase11_event_iers_ut1.json
    - test/fixtures/ephemeris/phase11_event_reference.json
    - docs/data/astronomy-phase-11-event-qualification.json
  modified:
    - lib/core/engine/ephemeris/horizon_events.dart
    - test/core/engine/ephemeris/horizon_events_test.dart
    - docs/astronomy-replacement.md
    - scripts/ephemeris/README.md
    - website/content/planets-sky.mdx
key-decisions:
  - Numerical completeness uses the bounded residual model and complete coverage. A window with unresolved spans preserves certified crossings and withholds absence.
  - The candidate UTC and ground-height policy uses a 25 arcsecond residual allowance, a 0.00002 degree per second residual-rate allowance, and 30 seconds of timing allowance. The typed boundary applies that qualification separately from the numerical search.
requirements-completed: [AST-01, AST-02]
coverage:
  - id: D1
    description: A strict pair inside one former scan step is recovered and a certified rise survives a disjoint invalid span.
    requirement: AST-01
    verification:
      - kind: unit
        ref: test/core/engine/ephemeris/horizon_events_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: The independent CSPICE matrix reproduces event topology for named targets, a fixed direction, and observer-local windows.
    requirement: AST-02
    verification:
      - kind: integration
        ref: dart run scripts/ephemeris/validate_phase11_events.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_event_reference.json
        status: pass
    human_judgment: false
duration: 36min
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 02 · Horizon search and event qualification

The new search bounds extrema before excluding a crossing. It recovered two Arctic Sun crossings 185.4755 seconds apart inside one old 600-second scan bin. Exact touches have no event. A sample fault or exhausted budget can leave part of the window unresolved while an independently certified event remains available.

## Execution and commits

1. Independent narrow-pair tracer, bounded search and regression tests in `88ba432`.
2. Expanded offline event matrix, ledger and reproduction documentation in `a06710b`.
3. Planets Sky update in the separate website commit `428b3d6`.

Planning metadata remains local under `commit_docs: false`.

## Task Commits

1. **Task 1: Independent narrow-pair tracer and bounded search** — `88ba432`
2. **Task 2: Expanded event matrix, ledger and website science page** — `a06710b`, `428b3d6`

## Verification

- All 52 windows and 93 crossings matched topology and order. Measured ordinary events differed by at most 0.118695 s against the 5 s limit. The measured grazing subset differed by at most 4.250070 s against the 25 s diagnostic limit. Four separately reported predicted-orientation windows reached 0.045984 s.
- The candidate UTC and height comparison withheld both grazing windows. The 50 eligible windows matched with the reference height and the 0 m assumption, with maxima of 0.396302 s and 0.516174 s respectively. The planned 30 s tolerance bound accounts for sensitivity near the horizon. The old scan detected no sign change in the tracer's coarse bins.
- Regenerated the new fixture twice with exact inputs and checked byte identity. Audited the archived IERS rows against the complete pinned publication, and verified that a different Earth-orientation kernel was rejected. The original 72-window, 132-crossing fixture still matches with a 0.146722 s maximum. Its original mutable IERS publication was unavailable for regeneration.
- Exact midnight membership, a same-side touch in both directions, invalid spans and the finite evaluation budget were checked. The 24 focused Flutter tests passed. The full suite passed 1,521 tests with 12 skips and zero failures. Scoped Flutter analysis has zero findings. `git diff --check` passed.
- Strict source sync found all 91 originals and matching copies. Website TypeScript, ESLint, webpack, Turbopack, static consistency and production HTTP passed. The full repository supplied the Git-dependent static checks. Production Chrome and server logs were clean. Turbopack emitted the existing dynamic-filesystem tracing warning.
- Reviewed the updated science section at 1,230 × 900 and 390 × 860 with no horizontal overflow. Screenshots are `/tmp/astr-phase11-event-desktop.png` and `/tmp/astr-phase11-event-narrow.png`. This plan made no Flutter visual changes. Physical-device release checks stay in Phase 20.

## Handoff

Use `searchHorizonEvents` in the typed observing adapter. Its report exposes `crossings`, `unresolvedSpans`, `isComplete` and `wholeWindowSide`. The legacy projection throws `HorizonSearchIndeterminate` when work is incomplete. Numerical brackets are conditional on the documented solar-system and fixed-direction residual bounds. Source coverage and the UTC/site uncertainty screen must be applied at the boundary before claiming absence. A boundary sample is needed at the end, and an exact start crossing can need a preceding sample. An exclusive source endpoint must therefore be guarded when building the eligible subwindow.

## Deviations

Added a small offline IERS archive, plus the reproduction and science changes required to describe the active search. The event fixture uses the dated NAIF orientation kernel and the same pinned 2026-11-26 IERS publication as Plan 11-01. Exact touches can leave near-zero spans unresolved when numerical exclusion cannot establish the local topology.

## Self-Check: PASSED

All ten deliverable paths exist and all three commits are reachable on the active branch.
