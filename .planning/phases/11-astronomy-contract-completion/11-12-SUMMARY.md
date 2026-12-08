---
phase: 11-astronomy-contract-completion
plan: "12"
subsystem: catalogue
status: complete
tags: [object-visibility, qualified-ephemeris, geometric-altitude, current-input, website-docs]
requires:
  - phase: 11-05
    provides: qualified Object events and observer identity
  - phase: 11-14
    provides: qualified nights and whole-interval trajectories
provides:
  - required qualified Object graph and independently available Moon, event and weather layers
  - exact certified moonrise markers and distinct graph limitations
affects: [11-06, 11-07, 11-13]
tech-stack:
  added: []
  patterns:
    - required plot and independent interval-keyed layers
    - typed daily event result retained beside eligible in-range markers
key-files:
  created:
    - test/features/catalog/visibility_fixtures.dart
  modified:
    - lib/features/catalog/data/services/visibility_service_impl.dart
    - lib/features/catalog/domain/entities/visibility_graph_data.dart
    - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
    - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
    - lib/features/catalog/presentation/widgets/visibility_graph_painter.dart
    - docs/runtime-contracts.md
    - website/content/components/object-graph.mdx
    - website/src/components/app/app-object-graph.tsx
key-decisions:
  - Calculate the night by the captured observing-frame date so a same-frame minute tick cannot change the plot’s scientific input.
  - Keep Sun and Moon daily outcomes per civil date and draw only certified moonrises within the plot interval. The Moon layer retains the existing geometric-altitude-times-illumination definition.
  - Route a recoverable graph Retry through the required keyed result. Show the component’s Loading variant during its run, following the 4 December owner decision.
requirements-completed: [AST-01]
duration: 18 min
completed: 2026-12-04
actuals:
  tokens: 55499
  tasks: 2
  commits: 3
  plan_head_before: ab4881e5bbc62cdc8317b0b661e497f5871eadb5
  plan_head_after: e5ee446d10f5703a7b1b54fcc1b0fa5ad906cc39
---

# Phase 11 Plan 12 — Qualified Object visibility graph

The Object detail graph shows its qualified geometric curve as soon as the required night and trajectory are ready. It adds available clouds, Moon values and exact certified moonrises independently. A moonrise can be marked before the Moon’s geometric centre reaches 0°. Unsupported dates, missing verified height, polar day, computed-empty plots and final errors each retain their own status and no Retry.

| Task | Result | Commit |
| --- | --- | --- |
| Trace a qualified Object curve and independent crosses through its normal widget and provider | Qualified site and full interval checks, optional daily outcomes, exact marker painter, service doubles and synchronized live example | `7c84a01`, `9f9a767` |
| Prove supported empty, unsupported and recoverable results | Production-shaped widget tests for the required outcomes, sibling layers, assistive-technology text and Retry, plus painter verification of the precise marker position | `e5ee446` |

## Verification

- **Flutter.** The domain service, data service, input-state, graph widget and painter, Object detail and list-item suites passed **90 tests** (`/tmp/astr-phase11-plan12-tests.log`). The wave suite passed **1,685 tests** with **12 skips** in 54 seconds (`/tmp/astr-phase11-execution/wave10-full-flutter.log`). Changed production files analyzed with **no issues**. The broader scoped test analysis reported lint information on existing test files and initially highlighted added test formatting lints, which were corrected before commit. The 200% widget checks verified distinct required statuses, Retry availability and wrapping. The graph’s semantics report the certified moonrise time.
- **Website.** Source sync and check passed for **92 copies**. TypeScript, lint, webpack, Turbopack, static consistency and production HTTP all passed in that order in the production scratch copy. HTTP probes returned 200 with a clean browser console and server log. The site build preceded a brace-only analyzer correction in a mirrored Dart excerpt. Source parity was rerun afterward.
- **Visual evidence.** In `/tmp/astr-phase11-execution`, `object-no-marker-desktop.png` shows Object, Moon and cloud layers with an unresolved marker omitted. The files `object-{no-marker,unsupported,recoverable}-{desktop,narrow,zoom-200}.png` cover desktop, narrow and 200% views. Keyboard focus reached the website Retry, which switched only the graph to its Loading variant. Accessibility snapshots are alongside the captures.
- **Simulator.** `object-simulator.png` shows the app’s normal Jupiter route on iPhone 16 Pro, iOS 18.6, with a controlled Mumbai selection and the live JPL adapter, typed event cells, a geometric curve, independent clouds and one Moon marker. `object-simulator-unsupported-red.png` shows the March 2 cutoff in Red Mode at the accessibility-extra-large text setting. The status wraps within its frame with no Retry. The existing fixed graph axis and shared nav truncate labels at large text sizes. Layout changes to those shared elements are outside this plan.
- **Open human checks.** Native VoiceOver and native reduced-motion interaction were not run. Physical-device checks are assigned to Phase 20.

## Deviations

- Changed the painter as well as the named widget/provider files because the previous painter itself interpolated a marker from the Moon curve. Updated its existing source mirror and the graph science/chrome pages to document the exact marker and status treatments.
- The mock generator’s cold-cache cleanup touched three unchanged generated app providers before its prompt failed. Restored those exact tracked paths from the index and reran scoped generation in a scratch checkout, which produced the two specified mocks with the locked dependency. Only those mock outputs were copied back.
- `.planning` stays local under `commit_docs: false` and the repository’s staging rule. The orchestrator owns the shared tracking updates.

## Self-Check: PASSED

The 28 changed paths are present, the three task commits are reachable from the phase branch, `git diff --check` passed, and the staging index contains no planning or root instruction files.
