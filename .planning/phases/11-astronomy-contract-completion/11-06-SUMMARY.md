---
phase: 11-astronomy-contract-completion
plan: "06"
subsystem: ui
tags: [flutter, riverpod, forecast, astronomy, moon-phase, status, pill, website, react]

requires:
  - phase: 11-astronomy-contract-completion
    provides: "Typed astronomy failures (AstroDateUnsupportedFailure, AstroVerifiedHeightRequiredFailure, AstroCalculationFailure.recoverable) and the geocentric getMoonPhaseInfo coverage (11-01/02, 11-14)"
  - phase: 11-astronomy-contract-completion
    provides: "Owner pill + icon-Retry rules and HomeSkyHero moonPhase words (11-04, 11-09, 11-11, 11-12)"
provides:
  - "ForecastRepository maps the geocentric Moon phase to typed InputLimits (unsupported / heightRequired / calculationFailed, retryable only when recoverable) and carries them on the rating"
  - "forecastNightInputsProvider: a new key's nights with covered weather while Moon and rating are pending"
  - "ForecastScreen.nightNote: one quiet info pill per withheld rating; --% placeholders for missing cloud/Moon"
  - "Shared Forecast Retry covers a recoverable Moon failure, keyed to the current selection"
  - "Status page Forecast date / Forecast Retry source-backed cases; Pill page Forecast adoption"
affects: [phase-19-forecast-nightly-model, forecast, status, pill, runtime-contracts]

actuals:
  tokens: 21362
  tasks: 2
  commits: 4
plan_head_before: e5ee446d10f5703a7b1b54fcc1b0fa5ad906cc39
plan_head_after: ed7d2ac3b89ea2f0c04cf63fa10d44d654b876d5

tech-stack:
  added: []
  patterns:
    - "Missing Forecast fact keeps its place as --% (as the Moon card) with one quiet info pill in the AstrListRow trailing slot"
    - "Moon limits travel on CurrentInput.limits so the rating and the shared Retry read one typed reason"

key-files:
  created: []
  modified:
    - lib/features/forecast/data/repositories/forecast_repository.dart
    - lib/features/forecast/presentation/providers/forecast_provider.dart
    - lib/features/forecast/presentation/forecast_screen.dart
    - test/features/forecast/data/forecast_envelope_test.dart
    - test/features/forecast/presentation/forecast_screen_test.dart
    - docs/runtime-contracts.md
    - website/content/components/status.mdx
    - website/content/components/pill.mdx
    - website/src/components/app/component-playgrounds.tsx
    - website/content/source/lib/features/forecast/data/repositories/forecast_repository.dart
    - website/content/source/lib/features/forecast/presentation/providers/forecast_provider.dart
    - website/content/source/lib/features/forecast/presentation/forecast_screen.dart

key-decisions:
  - "11-06: A Forecast night with a withheld Moon phase keeps its date and covered cloud, shows Moon --% lit, and states the reason in one quiet info pill at the row's end (ForecastScreen.nightNote), never an AstrStatus block in the row (owner pill rule overrides the interrupted draft)"
  - "11-06: The Moon phase is geocentric at the night's UTC 22:00 sample; AstroDateUnsupportedFailure is missingCoverage/unsupported with no Retry, AstroCalculationFailure retries only when recoverable, an untyped failure never retries"
  - "11-06: The list's one shared Retry status also covers a recoverable Moon failure (kind error), runs once per key and is the spinner alone while running; rows keep facts and pills"
  - "11-06: A missing cloud value also shows Cloud --% (was omitted), so both facts keep their places in the row"

patterns-established:
  - "Forecast row: value, 'loading', or --% per fact; withheld rating = one info pill joining every reason with a middle dot; unsupported Moon date spoken in full"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "Typed Moon phase limits in ForecastRepository (unsupported, recoverable vs lasting calculation failure) with independent weather kept"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/forecast/data/forecast_envelope_test.dart#an unsupported Moon date keeps the typed limit and independent weather"
        status: pass
      - kind: unit
        ref: "test/features/forecast/data/forecast_envelope_test.dart#a Moon calculation failure is retryable only when its typed outcome is recoverable"
        status: pass
    human_judgment: false
  - id: D2
    description: "Unsupported Moon date through the normal Forecast path keeps selection, covered weather and row order, shows --% plus one pill, no Retry"
    requirement: AST-01
    verification:
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart#the Moon phase cutoff keeps covered weather and the normal night selection"
        status: pass
    human_judgment: false
  - id: D3
    description: "Recoverable Moon failure: one shared Retry, spinner alone in flight, rows keep facts, quiet recovery"
    requirement: AST-01
    verification:
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart#the recoverable Moon failure retries astronomy while keeping valid siblings"
        status: pass
    human_judgment: false
  - id: D4
    description: "Changed date replaces only superseded facts; zero/one/several facts keep row order, f8 spacing and one pill each; 200% narrow wrapping"
    requirement: AST-01
    verification:
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart#a new date retains its own covered weather while Moon calculations are pending"
        status: pass
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart#zero, one and several available facts keep the row order, spacing and one pill each"
        status: pass
      - kind: automated_ui
        ref: "test/features/forecast/presentation/forecast_screen_test.dart#200% text on a narrow screen wraps the Moon pill inside its night, in date order"
        status: pass
    human_judgment: false
  - id: D5
    description: "Website Status Forecast cases and Pill adoption docs, source-backed, all site gates green"
    verification:
      - kind: other
        ref: "website: tsc, lint, build, build:turbo, check, check --http prod (scratch copy)"
        status: pass
    human_judgment: false
  - id: D6
    description: "Visual acceptance on the app simulator plus Red Mode, reduced motion, screen reader, keyboard focus and real browser 200% text zoom"
    verification: []
    human_judgment: true
    rationale: "The plan's human-check; no simulator/device run was made and the browser 200% capture was not valid (see Issues). Recorded in .planning/WINDOWS.md."

duration: 10min
completed: 2026-12-04
status: complete
---

# Phase 11 Plan 06: Forecast availability and recovery Summary

**Forecast nights now keep their date, covered cloud and row order when the geocentric Moon phase is unsupported or fails. The Moon shows `--% lit` with one quiet info pill ("Date not supported" / "Moon phase unavailable") at the row's end. A recoverable failure joins the list's single shared Retry, and unsupported dates never offer one.**

## Performance

- **Duration:** 10 min this session (the interrupted draft session 2026-12-04 11:17 to 11:22 IST is not counted)
- **Started:** 2026-12-04T06:13:53Z
- **Completed:** 2026-12-04T06:24:02Z
- **Tasks:** 2
- **Files modified:** 12

## Accomplishments
- `ForecastRepository._moonAt` samples the phase at `night.toUtc()` and maps failures through `_withheldMoon`. `AstroDateUnsupportedFailure` becomes unsupported (missingCoverage, unsupportedRequest, no Retry). `AstroVerifiedHeightRequiredFailure` becomes heightRequired. Anything else is calculationFailed, retryable only for a recoverable `AstroCalculationFailure`. The rating carries `moon.limits`.
- `forecastNightInputsProvider` shows a new key's nights with their own covered weather while the Moon and rating load. `forecastResultProvider` consumes it, so both views use one weather decision.
- Forecast rows keep `Cloud --%` / `Moon --% lit` placeholders. One info pill per withheld rating (`ForecastScreen.nightNote`) joins every reason. An unsupported Moon date is heard as "Moon phase not supported for this date".
- The shared Retry status covers weather, zone and recoverable Moon failures. It is keyed to the selection, and while it runs it is the spinner alone.
- Website: the Status playground has Forecast date / Forecast Retry cases (React `ForecastStatusPreview` plus generated Flutter), the page quotes them from source, and the Pill page records the adoption. `docs/runtime-contracts.md` Forecast section is rewritten.

## Task Commits

1. **Task 1: Trace one unsupported astronomy date through the Forecast repository and screen**: `a000819` (feat, app + tests + runtime contracts), `542c2dc` (docs, website Status examples + mirrors)
2. **Task 2: Document and verify Forecast local state and real shared recovery behavior**: `79f5e12` (test), `ed7d2ac` (docs, Pill page)

**Plan metadata:** not committed (commit_docs false)

## Files Created/Modified
- `lib/features/forecast/data/repositories/forecast_repository.dart`: typed Moon limits, UTC sample, rating carries Moon limits
- `lib/features/forecast/presentation/providers/forecast_provider.dart`: `forecastNightInputsProvider`; result reads it
- `lib/features/forecast/presentation/forecast_screen.dart`: placeholders, `ratingNotes`/`nightNote` pill, keyed shared Retry incl. Moon
- `test/features/forecast/data/forecast_envelope_test.dart`: unsupported date and recoverable/lasting/untyped failure tests
- `test/features/forecast/presentation/forecast_screen_test.dart`: cutoff path, recoverable Retry, changed date, zero/one/several facts, 200% narrow pill
- `docs/runtime-contracts.md`: Forecast Moon, rating and ForecastScreen paragraphs
- `website/content/components/status.mdx`, `website/src/components/app/component-playgrounds.tsx`: Forecast cases
- `website/content/components/pill.mdx`: list-row placement and adoption rows
- `website/content/source/lib/features/forecast/...`: synced mirrors (3)

## Decisions Made
See key-decisions. The main one: owner rules replace the draft's per-row `AstrStatus` with the documented pill-in-`trailing` treatment.

## Deviations from Plan

### Auto-fixed Issues

**1. [Owner rule, overrides draft and plan wording] Per-row Moon status is a pill, not an AstrStatus**
- **Found during:** Task 1 (draft review)
- **Issue:** The interrupted draft put an `AstrStatus` (centred heading, f21 padding) inside each row's trailing slot, and stacked it under the row on narrow screens. That is a status block in the row, which the owner forbids. The plan's "use the existing AstrStatus" wording points the same way.
- **Fix:** The row keeps `--%` in the missing value's place, and one quiet info `AstrPill` sits in `AstrListRow.trailing` (documented as "a value or a pill"). The shared `AstrStatus` with labelled Retry stays only above the list, as before. Status/Pill docs and examples match.
- **Files modified:** forecast_screen.dart, status.mdx, pill.mdx, component-playgrounds.tsx, runtime-contracts.md
- **Committed in:** a000819, 542c2dc, ed7d2ac

**2. [Owner rule] Missing cloud also keeps its place as `Cloud --%`**
- **Found during:** Task 1
- **Issue:** Previously a withheld cloud value was simply omitted from the row's facts line.
- **Fix:** `Cloud --%` keeps the cell's place, consistent with the Moon. This is presentation only; the model is unchanged.
- **Committed in:** a000819

**3. [Rule 1 - Bug] Draft test left a SemanticsHandle undisposed**
- **Fix:** Dispose it at the end of the test body. **Committed in:** a000819

**4. [Scope note] docs/runtime-contracts.md and website/content/components/pill.mdx were not in files_modified**
- Both document this plan's behaviour (owner docs are authoritative, pipeline is website first). They were committed with the matching app or website commit.

**5. [Process] Tracer gate**
- The tracer `<verify>` has a `<human-check>`, which under end-of-phase reads as a stop. The run is yolo with `autonomous: true`, so I re-ran the automated tracer verify (39/39 green) and continued. The human-check items are handed to end-of-phase UAT and WINDOWS.md (D6).

---

**Total deviations:** 2 owner-rule corrections, 1 bug fix, 2 scope/process notes. **Impact:** presentation follows the owner's pill rules; the model and calendar behaviour are unchanged.

## Issues Encountered
- Website gates ran in a scratch copy (`node_modules` APFS-cloned, `.next` separate), because the owner's `next dev` (pid 50391) is using `website/.next`. Turbopack rejects a symlinked `node_modules`, hence the clone. The owner's server was not touched. My temporary `next start` on port 3119 was stopped.
- The 200% capture in the browser scaled the root font, which enlarged the docs page itself and cropped the shot. It is not valid evidence. Only the "no horizontal overflow" probe holds, so real browser text zoom is recorded as not verified.

## Verification (actual results)
- `flutter test --no-pub` forecast envelope + screen (Task 1 version): **39 passed**; with Task 2 tests + `token_mirror_test.dart`: **42 passed**
- Full suite `flutter test --no-pub`: **1692 passed, 12 skipped, 0 failed**
- `flutter analyze lib/features/forecast test/features/forecast`: 5 infos, all on lines not changed by this plan; 0 errors/warnings
- `node website/scripts/sync-source.mjs` + `--check`: **92 copies match**
- Website (scratch copy, in order): `tsc --noEmit` OK, `lint` exit 0, `build` (webpack) exit 0, `build:turbo` exit 0, `check` exit 0, `check -- --http prod` exit 0 ("all pages return 200", local 127.0.0.1:3107, no production endpoint)
- `git diff --check`: clean
- Screenshots reviewed (scratchpad `shots/`): Status Forecast date and Forecast Retry at 1440 and 520 wide, and the busy state (spinner alone, pill and rows kept). No console errors. Spoken text: "Moon phase not supported for this date".
- **Not run:** app simulator/device, Red Mode, reduced motion, VoiceOver/TalkBack, keyboard focus walk, real browser 200% zoom (logged to WINDOWS.md).

## User Setup Required
None.

## Next Phase Readiness
- All of the phase's plans now have summaries once this one is recorded. Phase 19 still owns whole-night Forecast guidance (the rating remains the one-hour 22:00 sample).

---
*Phase: 11-astronomy-contract-completion*
*Completed: 2026-12-04*

## Self-Check: PASSED
- Commits a000819, 542c2dc, 79f5e12, ed7d2ac are ancestors of HEAD.
- SUMMARY, forecast_screen.dart and status.mdx exist.
- Planning-docs commit: not made (commit_docs false; the SDK commit call was declined by the permission classifier).
