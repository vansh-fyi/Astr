---
phase: 11-astronomy-contract-completion
plan: "11"
subsystem: dashboard-providers
tags: [flutter, riverpod, astronomy, sky-verdict, prime-view, highlights, darkness, nextjs]

requires:
  - phase: 11-10
    provides: typed night plot (nightPlotInputKeyProvider, nightPlotResultProvider, nightPlotMoonResultProvider), certified rise markers
  - phase: 11-14
    provides: qualified observingNightAtSite, altitudeTrajectory, getPositionForSite; Earth-rotation range to 2027-02-27; recoverable kernel retry
provides:
  - Home's one qualified night in night_window_provider.dart (nightPlot* key, result, state, interval; siteNightKey, availabilityOf, astronomyFailureOf, astronomyLimitOf, altitudesAt; ObservingNightUnavailable)
  - nightWindowProvider (and so observerSelectionProvider) as a projection of that night
  - Sky verdict, night facts, darkness, Prime View and highlights on the qualified site, time and curve operations, keyed by the effective site
  - GuidanceInput.astronomy / moonPhase and InputLimitation.heightRequired / calculationFailed, with hero words and Retry routing
  - astronomyProvider without the zero-illumination substitute
affects: [11-07, 11-12, 11-13, verify-work 11]

actuals:
  tokens: 61411
  tasks: 2
  commits: 4
plan_head_before: f9421d207b4843d00dcf7e490f05630a4d9ccaef
plan_head_after: 9b7a444256e814a9d161e843a865414361117723

tech-stack:
  added: []
  patterns:
    - "One typed Home night below every other Home provider; consumers project it instead of computing their own"
    - "Site-dependent keys built with siteNightKey (place, IANA zone, effective height and source, frame)"
    - "Hourly altitudes read from a whole-interval curve's own samples (altitudesAt); a missing sample is a failure, never clamped"
    - "Astronomy withholding as an InputLimit: unsupported and heightRequired never retryable; calculationFailed retryable only when recoverable"

key-files:
  created: []
  modified:
    - lib/features/dashboard/presentation/providers/night_window_provider.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/dashboard/presentation/providers/darkness_provider.dart
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - lib/features/dashboard/presentation/providers/prime_view_provider.dart
    - lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
    - lib/features/astronomy/presentation/providers/astronomy_provider.dart
    - lib/features/astronomy/domain/entities/astronomy_state.dart
    - lib/core/providers/observer_input_provider.dart
    - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - docs/runtime-contracts.md
    - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart
    - test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart
    - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart
    - website/content/components/sky-hero.mdx
    - website/content/components/conditions-graph.mdx
    - website/content/components/highlights.mdx
    - website/content/planets-sky.mdx
    - website/src/components/app/playground.tsx
    - website/content/source/manifest.json

key-decisions:
  - "The 11-10 nightPlot* providers became Home's one night and moved to night_window_provider.dart (re-exported from home_facts_provider.dart); observingFrameDate and nightHours moved with them (re-exported from sky_verdict_provider.dart), so the import graph has no cycle and no provider waits on its consumers"
  - "nightWindowProvider throws ObservingNightUnavailable with the typed Failure for anything but a computed night, so ObserverSelection never carries an unqualified night"
  - "The verdict, night facts and highlights read Sun/Moon altitudes from qualified whole-interval curves; a missing hourly sample withholds the result (the old clamp to the last point is gone)"
  - "Night facts need the same supported night, height and kernel: on an unsupported date or height requirement the card reads its existing 'Sky data is missing'; weather and the geocentric phase stay"
  - "Prime View keys on nightPlotInputKeyProvider and reads nightPlotMoonResultProvider, rechecked to span exactly the night; NightMoon and observingNightResultProvider are removed"
  - "Hero words for astronomy limits use the copy contract: Date not supported, Needs verified height, Night unavailable, Moon phase unavailable; Retry only for a recoverable failure, re-asking the shared night and phase"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "Verdict reads the qualified night and curves on the selected site; unsupported date, height required, recoverable and final failures, unsupported Moon curve, a curve missing an hour, a failed phase; the phase and other facts stay"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart#one qualified night on the shared site (11-11: D-03, D-08 to D-11, D-13)"
        status: pass
    human_judgment: false
  - id: D2
    description: "A new verified height is a new key; date and site race: a late night for a superseded date or place never becomes the current verdict"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart#date and site race"
        status: pass
    human_judgment: false
  - id: D3
    description: "Highlights and Prime View on the qualified seams: site keys, unsupported night, one body outside coverage with the phase kept, height required, a short curve, unsupported Moon curve, and a new place while its curve is pending"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart#qualified inputs on the shared site"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart#Prime View on the shared night and Moon curve (11-11)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Hero words and Retry for astronomy limits"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/home_sky_hero_test.dart"
        status: pass
    human_judgment: true
    rationale: "New hero lines reuse the documented notes slot and copy-contract words; the owner has not reviewed them on device. Website hero page screenshots viewed at 1440 and 520."

duration: about 19 min wall time (17:31Z to 17:50Z)
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 11: Home guidance on one qualified night Summary

**Every Home night consumer now reads one typed night on the shared site and qualified curves and positions, keyed by place, time zone, effective height and frame. An unsupported date, a height requirement or a failure withholds only the guidance that needs it, and nothing is computed from a zero Moon, a clamped curve or a clipped night.**

## Performance

- **Duration:** about 19 minutes (2026-12-03T17:31:22Z to 17:50:19Z)
- **Tasks:** 2 of 2 (Task 1 tracer; Task 2)
- **Files modified:** 31, measured from the ledger base

## Accomplishments

- **One night.** `night_window_provider.dart` now holds Home's typed night (`nightPlotInputKeyProvider`, `nightPlotResultProvider`, `nightPlotStateProvider`, `nightPlotInterval`) with the shared helpers. It reads only the observer, the site and the qualified boundary. `nightWindowProvider`, and so `observerSelectionProvider`, is a projection of it. The coordinate-only `observingNightResultProvider` route and `NightMoon` are retired.
- **Sky verdict.**
  - Keyed by the site night.
  - Reads the typed night first. Then the zone and weather, as before.
  - Then the geocentric phase (`moonPhaseResultProvider`, replacing `astronomyProvider`'s zero fallback).
  - Then the Sun's and Moon's whole-interval curves, read at each hour's own sample.
  - Each missing input becomes one local `astronomy` or `moonPhase` limit.
- **Night facts** use the same night and curves. **Darkness** is keyed by the site and hour, with the Moon from `getPositionForSite`.
- **Prime View** reads the same night and the graph's whole-night Moon curve, rechecked to span the night, plus the phase. Failures are typed, never a moonless window.
- **Highlights** use qualified curves and positions. They show Date not supported, Needs verified height or Positions unavailable, never an empty feed.
- **astronomyProvider** waits for the observer. `AstronomyState.initial()` (zero illumination) is removed.
- **Hero.** It shows Date not supported, Needs verified height, Night unavailable or Moon phase unavailable. Retry appears only for a recoverable failure, and it invalidates the shared night or phase.

## Task Commits

1. **Task 1 (tracer): trace one qualified night through Home guidance.** `38bdac5` (feat, app) and `5ff733f` (docs, website).
   - Tracer gate: the human-verify mode is end-of-phase and the verify step is automated only. I re-ran the verify step (29 verdict tests, scoped analyze, sync), it passed, and I continued.
2. **Task 2: carry qualified inputs to the remaining Home callers.** `9c9f78c` (feat, app) and `9b7a444` (docs, website).

Measured: 4 commits (`git rev-list --count f9421d2..HEAD`). Plan metadata was not committed because `commit_docs` is false.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2: correctness] The hero needed words and honest Retry for astronomy limits**
- **Found during:** Task 1.
- **Issue:** Without them, a withheld verdict with no named input fell back to "Couldn't load this information. Try again." with Retry, even for an unsupported date (against D-03).
- **Fix:**
  - Added `GuidanceInput.astronomy` and `moonPhase`, and `InputLimitation.heightRequired` and `calculationFailed`.
  - Added the hero labels.
  - Retry now invalidates the shared night or phase.
  - Website: sky-hero page preview, a DocNote line, and Date/Height/Night playground options.
- **Files:** `observer_input_provider.dart`, `home_sky_hero.dart`, `sky-hero.mdx`, `playground.tsx`.
- **Commits:** `38bdac5`, `5ff733f`.

**2. [Rule 1: bug] A clamped curve and zero substitutes**
- The verdict and night facts sampled `points[(i*4).clamp(...)]`, which repeated the last point when a curve was short. They now use `altitudesAt`, which fails if a sample is missing.
- `AstronomyNotifier` returned a zero-illumination state while loading and on error. Both are removed.

**3. [Scope] Files outside the plan's list**
- `home_facts_provider.dart`: the shared night moved out, the old route and `NightMoon` were retired, and the night facts were migrated.
- `astronomy_state.dart`: removed `initial()`.
- `docs/runtime-contracts.md`.
- Test doubles in `conditions_card_test`, `atmospherics_sheet_test` and `home_screen_test`, moved to the qualified seams.
- Website pages `planets-sky.mdx`, `highlights.mdx` and `conditions-graph.mdx`. Their prose and excerpts named the retired providers or the coordinate-only route.

**4. [Test expectation] Three conditions-card tests**
- These tests mixed a scripted coordinate-only sky (for the night facts) with the real adapter (for events). Now that the facts share the qualified route, they expect "Sky data is missing" on an unsupported date, on a height requirement, and after the kernel load failure.

**Total deviations:** 2 auto-fixed issues, 1 scope note, 1 test-expectation change. **Impact:** all within AST-01 and D-03/D-10/D-13. No layout changes.

## Verification (actual results)

- **Task 1 verify:** `sky_verdict_provider_test`: 29 passed. Scoped `flutter analyze` on night_window, sky_verdict and darkness: no issues.
- **Task 2 verify:** `sky_verdict_provider_test` + `tonight_highlights_provider_test`: 43 passed. Scoped `flutter analyze` on all 6 plan files, plus home_facts, astronomy_state and the test: no issues.
- **Full `flutter test`:**
  - After Task 1: 1648 passed, 12 skipped, 0 failed.
  - Final: 1657 passed, 12 skipped, 0 failed (baseline 1633 / 12 / 0).
- **Other checks:** `git diff --check` clean on every staged set. `node website/scripts/sync-source.mjs` plus `--check`: 92 copies match (night_window_provider.dart added to the manifest).
- **Website gates:** run in order after each website change (Task 1 and Task 2). Every time: `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (all pages 200, Chrome console clean, server log clean).
- **Servers:** my `:3111` `next start` is stopped, and the check's `:3107` is not listening. The owner's `:3000` was not touched.

## Screenshots reviewed

- Sky hero page at 1440 and 520 (headless Chrome against my `:3111` server): the new "No verdict / Date not supported" preview and the Limitation control with Date, Height and Night. Both wrap cleanly at 520.
- Task 2's website changes were prose and excerpts only, so I took no screenshots for them.
- Not captured: app simulator, Red Mode, device screen reader, 200% text on the web.

## Known limitations / open questions

- After a recoverable kernel failure, the conditions card's times Retry reloads the day events only. The card's night facts recover when the hero's or the graph's Retry re-asks the shared night, or on a key change. They do not recover from the times Retry.
- The new hero words ("Date not supported", "Needs verified height", "Night unavailable", "Moon phase unavailable") come from the copy contract and 11-10. The owner has not reviewed them on device.
- The Objects screens (11-12) and the catalogue still use the coordinate-only calls. 11-07 retires them.

## Self-Check: PASSED

- FOUND: lib/features/dashboard/presentation/providers/night_window_provider.dart
- FOUND: lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
- FOUND: lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
- FOUND: lib/features/dashboard/presentation/providers/prime_view_provider.dart
- FOUND: website/content/source/lib/features/dashboard/presentation/providers/night_window_provider.dart
- FOUND commits: 38bdac5, 5ff733f, 9c9f78c, 9b7a444 (all ancestors of HEAD)
