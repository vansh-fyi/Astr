---
phase: 10-current-baseline-and-runtime-consistency
plan: "01"
subsystem: ui
tags: [flutter, riverpod, react, observer-input, weather, cloud-bar]
status: complete
requires:
  - phase: quick-261012-p4h
    provides: Existing Astr design system and migrated Home components
provides:
  - ObserverInputKey and CurrentInput presentation projection
  - Current-input Home cloud loading, neutral failure and functional Retry
  - Matching React, canonical Flutter and source-backed cloud examples
  - Baseline, verification and account-prerequisite ledger
affects: [10-02, 10-03, 10-08, 10-09, 10-10, 10-11, 10-12]
actuals:
  tokens: 25411
  tasks: 2
  commits: 16
plan_head_before: 89bc56fe4b73de74203c28b380d66293593778b8
plan_head_after: 5260c61a79b7dd8b40e4a52cbf230ba027e92dc2
tech-stack:
  added: []
  patterns: [Exact scientific-input presentation keys, shared inline recovery]
key-files:
  created:
    - lib/core/providers/observer_input_provider.dart
    - docs/phase-10-reconciliation.md
    - website/public/licenses/cupertino-icons.txt
  modified:
    - lib/features/dashboard/presentation/providers/weather_provider.dart
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - lib/core/design/astr_widgets.dart
    - website/content/flutter/astr_widgets.dart
    - website/content/components/cloud-bar.mdx
    - website/content/components/conditions-card.mdx
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/core/design/astr_widgets_test.dart
key-decisions:
  - Retain payloads only for their exact relevant scientific key; weather keys use UTC hours, excluding display names and minute ticks.
  - Owner approved a spinner for this cloud readout, neutral inline failure text and Retry, and a library circled-info icon with f8 inner and f21 outer spacing.
  - Owner presentation approval does not close unrun device, live Red Mode or scientific qualification.
patterns-established:
  - CurrentInput.forKey synchronously removes retained values when observer inputs change.
  - Missing cloud is null, preserving genuine measured zero.
requirements-completed: [DOC-01, DOC-02, DOC-03, RUN-01, RUN-02]
coverage:
  - id: D1
    description: Current-input cloud tracer rejects first-frame and late-response identity leaks while preserving quiet same-input refresh and measured zero.
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: test/features/dashboard/presentation/widgets/conditions_card_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: Shared cloud spinner, neutral inline recovery and documented React/Flutter parity.
    requirement: DOC-01
    verification:
      - kind: automated_ui
        ref: test/core/design/astr_widgets_test.dart
        status: pass
      - kind: manual_procedural
        ref: Owner response "perfect, go ahead" after latest info-icon preview
        status: pass
    human_judgment: true
    rationale: Owner explicitly accepted the latest visual presentation; live mobile and Red Mode visual review remain separate open evidence.
  - id: D3
    description: Baseline and prerequisite ledger distinguishes actual checks, historical evidence and unknown account access.
    requirement: DOC-02
    verification:
      - kind: other
        ref: docs/phase-10-reconciliation.md
        status: pass
    human_judgment: false
duration: 796min
completed: 2026-11-01
---

# Phase 10 Plan 01: Current-input cloud tracer and baseline Summary

**Home cloud values now follow their scientific input key, with a shared spinner and neutral, functional inline recovery documented in React and Flutter.**

## Performance

- Tasks: 2/2 implemented and committed; tracer approved by owner with **“perfect, go ahead”** after the final circled-info revision.
- Files changed in the committed plan range: 23.
- Elapsed execution window: 2026-10-31T17:42:40Z through final implementation/evidence commit 2026-11-01T06:58:51Z, 796 minutes including usage interruption and owner review pauses; not continuous active work.
- Actual tokens: 25,411, measured as ceiling of characters/4 over `git diff 89bc56f..5260c61`; 16 commits measured from the persisted plan ledger. No new production work or test reruns during approval close-out.

## Accomplishments

- Selecting B clears A's cloud percentage in the first frame; a late A result cannot appear under B. Same-key refresh retains valid data quietly, and measured 0% remains data.
- The approved cloud-only loading treatment is the existing f13 spinner, static under reduced motion. Unavailable cloud keeps an empty Mag.m2 track, neutral Space Grey message and a simple underlined Retry without button sizing or fill. Retry performs a new repository fetch and returns through loading to the recovered measurement.
- A decorative `CupertinoIcons.info_circle` at f13 accompanies the message: f8 inside the pair, f21 before Retry. The exact installed Cupertino font outline supplies the matching shared web glyph, with source/hash/MIT attribution; no new package or web font.
- Canonical Flutter and app mirror, React implementation, playground, affected component pages, source manifest/copies and baseline ledger move together. Existing owner edits were preserved, and app/site commits remain separate.
- Runtime/handoff prefaces distinguish the existing active JPL and completed redesign baseline from pending Phase 10 integration. Official Apple/Google prerequisite links are dated in the ledger; account type, access, verification, testers and physical devices remain unknown.

## Public Contract for Later Plans

`ObserverInputKey` extends Equatable. Required fields: `double latitude`, `double longitude`, `String model`. Optional fields: `DateTime? instant`, `DateTime? intervalEnd`, `String? identity`. `ObserverInputKey.fromContext(AstrContext, {required String model, DateTime? instant, DateTime? intervalEnd, String? identity})` captures coordinates and converts supplied times to UTC. Display names and selection generation are excluded: keys contain only scientifically relevant inputs.

`CurrentInput<T>` has constructors `pending(ObserverInputKey? key)`, `ready(ObserverInputKey? key, T? value)` and `failed(ObserverInputKey? key, Object? error)`. Fields/getters: `key`, `value`, `error`, `isLoading`, `hasValue`, `hasError`. `forKey(ObserverInputKey? current)` retains a result only when `current` is non-null and exactly matches; otherwise it returns pending. It is a presentation projection, not a replacement for repository envelopes.

`weatherInputKeyProvider` is `Provider<ObserverInputKey?>` using selected coordinates and the start of the selected UTC hour with model `weather-hour-v1`. Name/minute changes do not change that key. `weatherInputResultProvider` is `FutureProvider<CurrentInput<Weather>>`, capturing the key before awaiting `weatherProvider.future`. `weatherInputStateProvider` is `Provider<CurrentInput<Weather>>`, checking identity synchronously before retained data is exposed. Only the ConditionsCard cloud region is migrated by this plan; other consumers remain for later plans.

`AstrCloudBar.value` and `AstrConditionsCard.cloud` are nullable doubles. `AppCloudBar.value` is `number | null`. Cloud APIs expose `message`/`cloudMessage` and `onRetry`/`onCloudRetry`; ConditionsCard maps typed failures to factual messages and invokes `WeatherNotifier.refresh()` for recovery. Missing input never becomes zero.

## Task Commits

1. **Task 1: Current-input cloud tracer and approved revisions** — `6773fb2`, `ee5e458`, `cf77442`, `a982a9f`, `231710e`, `7d1c4d0`, `a09a74c`, `1a0fc3a`, `f10a89f`, `93081e0`, `462db3d`, `b984e19`.
2. **Task 2: Baseline and evidence ledger** — `c68b64f`, `862d38f`, `cbb2eb7`, `5260c61`.

Task 1 and owner-requested presentation revisions:

| Commit | Change |
| --- | --- |
| `6773fb2` | RED cloud selection race and loading semantics |
| `ee5e458` | Current scientific-input guard and Home consumer |
| `cf77442` | Initial documented web/canonical Flutter/source parity |
| `a982a9f` | RED actionable recovery test |
| `231710e` | Spinner, factual failures and real Retry |
| `7d1c4d0` | Matching website and canonical Flutter recovery |
| `a09a74c` | RED inline geometry test |
| `1a0fc3a` | Neutral inline Retry without layout expansion |
| `f10a89f` | Inline neutral web/docs parity |
| `93081e0` | RED grouped info-icon and spacing test |
| `462db3d` | Library icon/message grouping and attribution |
| `b984e19` | Sourced shared web glyph and spacing parity |

Task 2 and updated evidence:

| Commit | Change |
| --- | --- |
| `c68b64f` | Runtime baseline and release prerequisites |
| `862d38f` | Spinner/recovery evidence |
| `cbb2eb7` | Inline layout evidence |
| `5260c61` | Final icon provenance and grouped-spacing evidence |

Metadata commit: intentionally skipped (`commit_docs=false` and repository prohibition on staging `.planning`). Orchestrator owns STATE/ROADMAP/requirement progress updates.

## Verification and Evidence

- Latest focused Flutter run: **28 passed, zero failed/skipped**, `/tmp/10-01-info-green.log`; includes cloud/widget/token-mirror/Red Mode and weather-provider tests. Existing first-frame A→B, late A, quiet refresh and genuine zero tests pass, as does real timeout → Retry → second fetch → spinner → measured zero recovery.
- Latest focused analysis: **4 pre-existing info findings, zero introduced findings/errors** (`/tmp/10-01-info-analysis.log` versus `/tmp/10-01-baseline-analysis.log`). Initial broad lib/test analysis reported 1,356 findings and zero errors; whole project is not analysis-clean. Full suite not rerun.
- Ordered website checks all passed in isolated `/tmp/astr10-01/website`: `npx --no-install tsc --noEmit`, `npm run lint`, `npm run build` (webpack), `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. Logs `/tmp/10-01-info-{tsc,lint,webpack,turbo,check,http}.log`. HTTP: registered pages 200, Chrome console and server log clean.
- Root static check `/tmp/10-01-info-root-check.log` passed, including tracked-font protection; 47 source copies match. Approval close-out independently confirmed canonical/app widget and all three affected source copies byte-identical, inspected actual passing logs and reconciled all 16 commits on this branch; `git diff --check` passed.
- Screenshots reviewed by executor/orchestrator: `/tmp/10-01-info-{loading-final,desktop-error,narrow-error,text200-error,reduced-loading,focus}.png`. Browser measurements in `/tmp/10-01-info-visual.json`: f13 icon, f8 inner gap, f21 action gap; Data/Loading/Error 75.203125px high at fitting width, unchanged without Retry. Keyboard and expanded web pointer recovery pass; zero browser errors.
- Owner accepted the final preview with **“perfect, go ahead”**. Review URL retained: http://127.0.0.1:3119/components/cloud-bar. Approval closes this tracer presentation gate only.

## Deviations from Plan

- **Owner-directed presentation changes:** the proposed percentage skeleton was replaced by the shared spinner for this one readout. Owner requested a dimmed error track, factual message and functional Retry, then neutral Space Grey inline link treatment to reserve red for critical cases, then the existing library circled-info glyph with token grouping. These were implemented and verified directly in-session through the shared component pipeline; no separate fix planning.
- **Verification adapter:** an ignored local Node TAP runner executes the actual Flutter failing assertion because GSD's RED classifier accepts TAP/JUnit rather than Flutter expanded output. RED_EVIDENCE_OK records persist in phase JSON; no fabricated test output. No package installed.
- **Shared prerequisite scope:** minimal existing AppSpinner source was staged from owner-authored foundations while preserving unrelated foundation exports in the working tree. Existing Cupertino icon attribution was added to NOTICE and a website licence copy for the sourced vector.

## Issues Encountered

Usage-limit interruption required resuming existing edits; missing temporary logs were regenerated before completion. Screenshot font/paint timing produced a bad capture, which was replaced after fonts.ready and settled frames; the final named captures were actually inspected. No production code was re-executed during approval close-out.

## Known Stubs and Remaining Limits

No goal-blocking production stubs introduced. Nullable payloads and empty unavailable track are intentional state semantics, not fabricated stand-ins. This bounded tracer does not migrate other Home/Forecast/object consumers.

Live simulator first-frame behavior, live Red Mode visual review and physical-device/mobile acceptance remain **unrun/open** in WINDOWS entries 1/2; owner web presentation approval does not close them. Red Mode/200%/reduced-motion widget tests passed but are not live-device visual evidence. Full-suite, independent scientific, signing and release qualification were not run by this slice. No account creation, external messages, deployment, store submission or push occurred; no account access is implied.

## Next Plan Readiness

Approved tracer is closed and its shared API is available to dependency-ready plans 10-02/10-03, subject to orchestrator wave gates. Preserve exact scientific input identity and the accepted cloud-only presentation exception when expanding later consumers. Shared requirement IDs above record this plan's contribution, not completion of every Phase 10 requirement; phase-level progress remains orchestrator-owned.

## Self-Check: PASSED

All three key-created files exist; all 16 listed commits are ancestors of current HEAD; ledger base/head/count reconciled. Canonical Flutter and affected source mirrors match, latest verification logs exist and show the reported results, approval is explicit, and unrun device evidence remains open.
