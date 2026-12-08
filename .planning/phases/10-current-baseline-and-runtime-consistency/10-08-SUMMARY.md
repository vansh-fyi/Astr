---
phase: 10-current-baseline-and-runtime-consistency
plan: "08"
subsystem: runtime
tags: [flutter, riverpod, data-envelope, weather, zones, sky-verdict, home, design-system, retry]
status: complete
requires:
  - phase: 10-07
    provides: truthful startup readiness; Home without launch toasts
  - phase: 10-01
    provides: ObserverInputKey / CurrentInput keyed projection, DataEnvelope vocabulary
provides:
  - InputLimitation / InputLimit / GuidanceInput and CurrentInput availability, reason, provenance and limits; settledForKey
  - WeatherGuidanceEligibility (supported window, covered hours, validated values; WeatherAgePolicy.unresolved) and weatherSupportedWindowProvider
  - VisibilityState.location, guidanceFor(place) / ZoneGuidance, VisibilityNotifier.retry()
  - skyVerdictInputKeyProvider, skyVerdictResultProvider, skyVerdictStateProvider (legacy skyVerdictProvider removed)
  - AstrBusyAction / AppBusyAction, AstrStatus.actionBusy / AppStatus actionBusy, AstrSkyHero notes/onRetry/retryBusy (stale state removed)
  - HomeSkyHero and the Home background gated on the keyed verdict
affects: [10-09, 10-10, 10-11, 10-12, Forecast adapters, Phase 19 nightly model, Phase 20 device qualification]
actuals:
  tokens: 52000
  tasks: 3
  commits: 9
plan_head_before: 82e3d1ca02f15ecf2b44e55377a91846fa498a69
plan_head_after: 2833e8c08ea24e31ec382a9c23dad252cfde3660
tech-stack:
  added: []
  patterns:
    - "Guidance eligibility is an explicit decision with reasons, separate from refresh cadence and from payload presence"
    - "Keyed projections: a same-key reload keeps the settled value or limitation quietly; any other key is pending in the same frame"
    - "One local limit per withholding input; no combined partial-data state"
    - "Local Retry is one busy action routed to each input's owner (its dedup/backoff), then a quiet same-key reload"
key-files:
  created:
    - website/content/source/lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - website/content/source/lib/features/dashboard/presentation/providers/visibility_provider.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/home_sky_hero.dart
  modified:
    - lib/core/providers/observer_input_provider.dart
    - lib/features/dashboard/presentation/providers/weather_provider.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/dashboard/presentation/providers/visibility_provider.dart
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - lib/features/dashboard/presentation/home_screen.dart
    - lib/core/design/astr_widgets.dart
    - lib/core/design/astr_feedback.dart
    - test/features/dashboard/presentation/providers/weather_provider_test.dart
    - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart
    - test/features/dashboard/presentation/providers/visibility_race_test.dart
    - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart
    - test/core/design/astr_feedback_test.dart
    - test/core/design/astr_widgets_test.dart
    - docs/runtime-contracts.md
    - website/content/flutter/astr_widgets.dart
    - website/content/flutter/astr_feedback.dart
    - website/src/components/app/app-feedback.tsx (10-08 hunks only)
    - website/src/components/app/app-widgets.tsx (10-08 hunks only)
    - website/src/components/app/app-ui.css (10-08 hunk only)
    - website/src/components/app/playground.tsx (10-08 hunks only)
    - website/content/components/status.mdx
    - website/content/components/sky-hero.mdx
    - website/content/components/sky-state.mdx (10-08 hunks only)
    - website/content/weather-clouds.mdx
    - website/content/offline.mdx
    - website/content/source/manifest.json (10-08 lines only)
    - website/src/components/app/component-playgrounds.tsx (owner-untracked; edited in place, not committed)
key-decisions:
  - "Weather usability is decided from the supported window (today ±2 local days), every requested hour being covered and validated values; elapsed age withholds nothing because no scientific limit is established (WeatherAgePolicy.unresolved). The 30-minute cadence only sets refreshDue, never shown."
  - "A covered valid hour stays usable through stale, failed, backing-off or unpersisted refreshes; the reason is preserved internally."
  - "Unsupported coverage (outside the window, missing coverage, confirmed absence, unsupported request) has no Retry; corrupt, not covered, retrieval failures (except denied) and invalid values are retryable."
  - "Zone guidance is per place: a state settled for another place is pending; compatible stale measurements are usable; absence is never Zone 1."
  - "The sky verdict runs only with usable zone and weather for every night hour, keyed by place and observing frame; otherwise one InputLimit per input and no verdict."
  - "Recovery always builds a fresh state/envelope (copyWith cannot clear a reason); hourlyForecastProvider derives from weatherForecastProvider so one request serves all consumers."
  - "AstrSkyHero loses its stale state; note on data is only a material disclosure; Retry busy keeps the button in place, disabled, announced In progress."
  - "Home hero Retry is one-at-a-time, routed to WeatherNotifier.refresh and VisibilityNotifier.retry, then a quiet same-key reload; no success toast."
patterns-established:
  - "settledForKey(AsyncValue<CurrentInput<T>>, key) is the shared keyed projection for presentation"
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - id: D1
    description: "Envelope-bearing weather/zone eligibility contract (WeatherGuidanceEligibility, ZoneGuidance, CurrentInput limits) with table-driven availability/reason cases, recovery clearing and races"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/weather_provider_test.dart"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/visibility_race_test.dart"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/data/repositories/cached_weather_repository_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "Shared local Retry-busy action, quiet sky hero and status (React, Flutter source, app mirror), with zero/one/many local limitations and 200% text reflow"
    requirement: DOC-02
    verification:
      - kind: automated_ui
        ref: "test/core/design/astr_feedback_test.dart, test/core/design/astr_widgets_test.dart, test/core/design/token_mirror_test.dart"
        status: pass
      - kind: other
        ref: "website: tsc, lint, build, build:turbo, check, check --http prod (index export and working-tree copy)"
        status: pass
    human_judgment: true
    rationale: "Plan human-check: live status/hero/sky-state examples at desktop/narrow, 200% text, reduced motion and Red Mode need owner review; only build checks and headless screenshots were taken."
  - id: D3
    description: "Home hero and background gated on the keyed verdict: first-frame removal for a new place, local limitation copy, Retry eligibility/dedup and quiet recovery"
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: "test/features/dashboard/presentation/widgets/home_sky_hero_test.dart"
        status: pass
      - kind: automated_ui
        ref: "test/features/dashboard/presentation/pages/home_screen_test.dart#a new place removes the previous sky background and verdict in the same frame"
        status: pass
    human_judgment: true
    rationale: "Plan human-check: simulator Home A→B/date, partial/unsupported weather, quiet refresh, explicit Retry and unavailable→recovered were not run."
  - id: D4
    description: "Runtime contract and sky-science/component pages document eligibility, quiet refresh and gating with source excerpts and synced mirrors"
    requirement: DOC-01
    verification:
      - kind: other
        ref: "node scripts/sync-source.mjs --check; npm run check"
        status: pass
    human_judgment: false
duration: 32min
completed: 2026-11-02
---

# Phase 10 Plan 08: Truthful guidance from weather and zone envelopes

**Home guidance now comes from an explicit eligibility decision. That decision uses the supported window, the covered hours and validated values, and never a refresh age. Missing or unusable weather and zone data withhold only the verdict and the sky picture, with a local reason. Retry is offered only when it can help, is deduplicated, and recovers quietly. A new place or night drops the old verdict and background in the same frame.**

## Performance

- **Duration:** about 32 min (this continuation; the interrupted first executor's time is not counted)
- **Started:** 2026-11-02T04:47:24Z
- **Completed:** 2026-11-02T05:19:02Z
- **Tasks:** 3
- **Files modified:** 37 committed, plus the owner-untracked `component-playgrounds.tsx` (edited in place)

## Accomplishments
- **Eligibility.** `WeatherGuidanceEligibility` gives a reasoned decision per requested hour. The zone has `VisibilityState.guidanceFor(place)`. The verdict is keyed by place and observing frame, with one `InputLimit` per withholding input.
  - Nothing is fabricated: no Zone 1, clear sky or moonless night.
  - No age cutoff is invented. The policy is recorded as unresolved.
- **Shared components.** `AstrBusyAction`/`AppBusyAction` and `AstrStatus.actionBusy` provide local Retry-busy semantics. `AstrSkyHero` lost its stale badge state and gained `notes`, `onRetry` and `retryBusy`, in React first, then the Flutter source, then the byte-identical app mirror.
- **Home.** `HomeSkyHero`, the background and the conditions card read `skyVerdictStateProvider`. The legacy envelope adapter is gone.

## Task Commits
1. **Task 1: Envelope-bearing eligibility.** `81b0d89` (test, RED), `9e90957` (feat, app + runtime contract), `438d40d` (docs, website pages, manifest, mirrors)
2. **Task 2: Shared local status/hero.** `eda0f2d` (test, RED), `a063762` (feat, website: React, CSS, Flutter source, pages, playground), `c4ce9a6` (feat, app mirrors + hero consumer)
3. **Task 3: Home gating.** `2125d1a` (test, RED), `d85cb86` (feat, app), `2833e8c` (docs, website pages, manifest, mirrors)

**Plan metadata:** commit intentionally skipped (commit_docs=false; `.planning` is never staged).

## TDD
- **Continuation context.** The interrupted executor left about 440 uncommitted lines in the four provider files and no tests. Those edits were reused. RED was verified against HEAD as follows:
  - **Task 1:** a HEAD copy (`/tmp/astr10-08-red`) with HEAD lib files plus compile stubs that keep HEAD semantics. The stubs treat payload presence as validity and have no window, no place check, no Retry and no previous-value reuse guard. 36 of 70 tests failed.
  - **Task 2:** the same copy, with stubs that only accept the new parameters. 7 failed.
  - **Task 3:** the working tree while `lib/` was identical to HEAD.
- **Evidence.** `10-08-eligibility-red-evidence.json`, `10-08-local-state-red-evidence.json` and `10-08-home-gate-red-evidence.json` are all `RED_EVIDENCE_OK`.
  - Task 1 targets failed on: NaN weather emitted, A's verdict shown under B, A's zone usable for B.
  - Task 2 targets failed on: busy button still enabled, no hero Retry, stale state shown.
  - Task 3 targets failed on: missing Phase 10 copy, no Retry to tap.
- **Order.** Every `test(...)` commit precedes its `feat(...)` commit. No refactor commits.

## Decisions Made
See `key-decisions`.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Consumers of the renamed verdict provider**
- **Found during:** Task 1. The previous executor's rename broke `conditions_card.dart`, `home_sky_hero.dart` and `home_screen.dart`.
- **Fix:** Task 1 kept a temporary `skyVerdictProvider` envelope adapter. Task 3 moved all consumers to `skyVerdictStateProvider` and removed the adapter.
- **Unlisted files touched:** `conditions_card.dart` and `conditions_card_test.dart`.
- **Commits:** `9e90957`, `d85cb86`

**2. [Rule 1 - Bug] The conditions card misread the new failure**
- **Found during:** Task 1.
- **Issue:** The card's weather message and Retry assumed raw `Failure` types, and with a non-cache repository the hourly and envelope providers each fetched.
- **Fix:**
  - The card maps `InputLimit` and reason to its message and offers Retry only when retryable.
  - `hourlyForecastProvider` now derives from `weatherForecastProvider`, so there is one request per change.
- **Commit:** `9e90957`

**3. [Rule 1 - Bug] A non-cache weather repository was reported as an unsupported request**
- **Found during:** Task 1. This was HEAD behaviour.
- **Fix:** It now keeps its hours or its own failure reason.
- **Commit:** `9e90957`

**4. [Rule 1 - Bug] The verdict key could throw synchronously**
- **Found during:** Task 3.
- **Issue:** `observingFrameDate` throws when a time zone cannot be resolved, which crashed Home widget tests.
- **Fix:** It falls back to the UTC frame, and the verdict itself reports the failure.
- **Commit:** `d85cb86`

**5. [Rule 2 - Missing critical] Zone Retry owner**
- **Found during:** Task 1.
- **Issue:** The zone had no Retry owner.
- **Fix:** Added `VisibilityNotifier.retry()`. It keeps the limitation until the answer arrives, and the zone repository already shares in-flight requests.
- **Commit:** `9e90957`

### Scope notes
- **Owner hunks left unstaged.** Only 10-08 hunks of `app-feedback.tsx`, `app-widgets.tsx`, `app-ui.css`, `playground.tsx`, `sky-state.mdx` and `manifest.json` were staged, via HEAD-based patches with `git apply --cached`.
- **Not committed.** `component-playgrounds.tsx` is owner-untracked; its status playground got a "Retry in progress" toggle in place.
- **`data_envelope.dart` unchanged.** Recovery builds fresh envelopes and states, so no clear API was needed.
- **Copy choice.** The hero uses per-input copy rows (weather time, weather place/time, light pollution, load failure) rather than the general "Observing guidance is unavailable without weather data." The hero heading already says No verdict.

**Total deviations:** 5 auto-fixed (3 Rule 1, 1 Rule 2, 1 Rule 3). **Impact:** all were needed for correctness or compilation. No new dependency, no cache schema change, no new formula.

## Issues Encountered
- **Gallery Retry.** The sky-hero MDX gallery is server-rendered, so it cannot pass a Retry callback. The busy Retry is shown in the client playground instead.
- **Analyzer.** Only infos remain in the touched files (relative import, `only_throw_errors`, test style). No errors or warnings.

## Verification
- **Focused tests:**
  - Task 1 verify: 88 passed.
  - Task 2 verify, including `token_mirror_test`: 67 passed.
  - Task 3: `home_sky_hero_test` (10), `home_screen_test` and `sky_verdict_provider_test` passed.
- **Full Flutter suite:** 1090 passed, 12 skipped, 0 failed (`/tmp/10-08-full-suite.log`).
- **Website:** the six ordered checks passed twice:
  - on the committed index export `/tmp/astr10-08-index/website`;
  - on the working-tree copy with the owner's pages, `/tmp/astr10-08/website`. That run came before a final one-line sky-hero MDX fix, which the index run included.
- **Captures:** `/tmp/10-08-site-{sky-hero,status,sky-state}-{desktop,narrow}.png` and `/tmp/10-08-site-{weather-clouds,offline}-desktop.png`, taken from a server I started on port 3118 and then stopped. The owner's server on 3000 was not touched.
- **Not run:** the plan's human checks. That means simulator Home A→B and date changes, partial and unsupported weather, quiet refresh, explicit Retry and recovery, and 200% text, reduced motion and Red Mode reviewed live. No scientific qualification is claimed from these repository tests.

## Known Stubs
None. The weather age policy is deliberately `unresolved` (no cutoff), as documented.

## Threat Flags
None new.
- T-10-15: guidance is gated by input, coverage and validity, and no clean conditions are fabricated.
- T-10-16: Retry is one busy action and reuses the existing repository dedup/backoff.

## User Setup Required
None.

## Next Phase Readiness
Ready for 10-09. Forecast still uses its legacy adapter. The shared `CurrentInput` and eligibility contracts are available to it.

## Self-Check: PASSED
- Created mirrors exist. All nine commits (`81b0d89` through `2833e8c`) are ancestors of HEAD. Measured: 9 commits since `82e3d1c`.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*
