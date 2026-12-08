---
phase: 11-astronomy-contract-completion
plan: '03'
subsystem: astronomy
tags: [jpl, rise-set, coverage, observer-site, riverpod]
requires:
  - phase: 11-01
    provides: CSPICE position comparison and the qualified time and height bounds
  - phase: 11-02
    provides: Bounded horizon search and the independent event fixture
provides:
  - A typed daily observing API on the existing JPL adapter
  - Explicit day and slot outcomes with site and model provenance
  - Separate UTC–TAI, Earth rotation and SPK coverage decisions
affects: [11-08, 11-14, 11-04, 11-05, 11-06, 11-07]
actuals:
  tokens: 21991
  tasks: 2
  commits: 4
commits: 4
plan_head_before: 428b3d62acc5d30b7f6d3e9e270f02833a0b29f9
plan_head_after: eaafbf947eec3dc50e4e630f16643e109afa53d1
tech-stack:
  added: []
  patterns: [half-open civil days, qualified horizon brackets, shared adapter and kernel memoization]
key-files:
  created:
    - lib/features/astronomy/domain/entities/astronomy_observer_site.dart
    - lib/features/astronomy/domain/entities/astronomy_outcome.dart
    - lib/features/astronomy/data/jpl_operation_coverage.dart
  modified:
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart
    - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
    - docs/runtime-contracts.md
    - docs/astronomy-replacement.md
    - website/content/planets-sky.mdx
    - website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart
key-decisions:
  - An independently certified crossing remains usable when another span fails or falls outside coverage. A partial result carries a day-level limitation and never certifies an empty slot.
  - The legacy daily events map delegates to the typed adapter and throws for unavailable or incomplete days. Its transit key retains the prior daily geometric altitude peak.
requirements-completed: [AST-01, AST-02]
coverage:
  - id: D1
    description: Certified crossings survive disjoint failures and clipped coverage, with typed uncertainty for affected slots.
    requirement: AST-01
    verification:
      - kind: integration
        ref: test/features/astronomy/data/jpl_observing_ephemeris_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: The active provider preserves qualified height, target IDs, supported times and independent event membership.
    requirement: AST-02
    verification:
      - kind: integration
        ref: test/features/astronomy/data/jpl_observing_ephemeris_test.dart
        status: pass
    human_judgment: false
duration: 12min
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 03 · Typed daily observing events

The shared JPL adapter returns certified rise and set crossings with WGS84 height and model provenance. A failed afternoon search can leave sunset indeterminate while retaining sunrise. An exclusive cutoff inside the observer's day preserves eligible crossings and prevents samples at or beyond the cutoff. A whole unsupported day and a failed calculation have distinct outcomes.

## Execution and commits

1. Typed JPL provider, coverage and integration tracer in `8ad3b67`. Website documentation and matching source in `222e17a`.
2. Day-level limitations and expanded runtime checks in `0c2edc7`. Website wording and source in `eaafbf9`.

Started at 04:18:47 UTC and closed after about 12 minutes. Planning metadata is local under `commit_docs: false`. Phase-wide requirements remain subject to the remaining plans and final verification.

## Task Commits

1. **Task 1: Typed daily JPL provider, coverage and documentation** — `8ad3b67`, `222e17a`
2. **Task 2: Day-level limitations and expanded checks** — `0c2edc7`, `eaafbf9`

## Verification

- The normal typed and legacy providers share one adapter. The bundled Greenwich trace matches CSPICE, and the provider tests a 23-hour day and shared midnight boundary. The lower-level search proves exact-once crossing membership at midnight. A disjoint sample failure and a cutoff after sunrise both preserve the sunrise with an indeterminate sunset. The cutoff probe observed no out-of-range evaluations.
- The active provider matched 72 crossings on 42 eligible observer-local days for all ten named NAIF targets within the 30-second policy. It withheld both slots in the Arctic grazing day. The fixture also checks a 25-hour day, verified heights, signed crossing order, polar whole-day outcomes, and a Moon rise with a confirmed absent set. Tests distinguish unsupported date, missing verified height, complete sample failure and transient kernel load failure followed by a successful retry.
- The offline validators passed all 720 position cases and the independent 52-window, 93-crossing reference matrix. Scoped Flutter analysis on seven files had zero findings. The final focused Flutter suite passed 27 tests. The full suite passed 1,528 tests with 12 established skips and zero failures. `git diff --check` passed.
- Strict source sync verified 91 mirrors. Website TypeScript, ESLint, webpack, Turbopack, repository static checks and production HTTP passed. Production Chrome and server logs were clean. Turbopack retained the existing dynamic-filesystem tracing warning. Reviewed the updated science text at 1,230 × 900 and 390 × 860 with no horizontal overflow. Screenshots are `/tmp/astr-phase11-typed-desktop.png` and `/tmp/astr-phase11-typed-narrow.png`.
- No Flutter visual surfaces changed in this plan. Physical-device release checks were not run and remain assigned to Phase 20.

## Decisions and handoff

Use `qualifiedObservingEphemerisProvider` for migrated callers. `dailyEvents(body, instant, site)` returns `AstronomyOutcome<DailyAstronomyEvents>`. `DailyAstronomyEvents.limitation` records partial coverage or uncertainty even when both slots retain a crossing. `AstronomyObserverSite`, `VerifiedEllipsoidalHeight` and `JplOperationCoverage` provide the common policy for 11-08. The adapter already clears a failed kernel-cache entry, which 11-14 can reuse for qualified night and trajectory retries.

The pinned DE442s has one segment for each active chain member. The gate reserves one light-day of the target's SPK emission chain and checks the Earth reception chain. It declines ambiguous chains. An exclusive cutoff clips before its first invalid sample. Whole-day classification requires full coverage and matching bounded topology. The code retains the existing geometric altitude peak under the legacy `transit` key. Fixed-direction events, other observing operations and screen callers follow their separate plans.

## Deviations

Added a day-level limitation so downstream callers can inspect an incomplete day even when each slot has one certified crossing. The implementation also clears failed JPL load attempts in this plan to make the daily operation's recoverability truthful.

## Self-Check: PASSED

All eleven deliverable paths exist. All four commits are reachable on the active branch, and the scoped commits pass the diff check.
