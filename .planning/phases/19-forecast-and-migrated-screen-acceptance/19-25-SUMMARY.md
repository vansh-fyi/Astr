---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "25"
subsystem: objects-acceptance
tags: [dart, tests, acceptance, objects, object-detail, red-mode]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: 21-night weather window (19-05), night-keyed sky sample providers (19-10), selected-night frame (19-08)
provides:
  - "State-to-test audit of Objects and object detail (every applicable state mapped to a named test, no row left uncovered)"
  - "objects_acceptance_states_test.dart: 21 tests plus 8 opt-in capture tests"
  - "Widget-rendered captures at phone and 320 narrow width, plain and under Red Mode, and four native simulator captures"
affects: [19-26, 19-27, 19-28, 19-29]

commits: 3
plan_head_before: 46f195dd9fa7151bf1024f0b0167c088e21b8163
plan_head_after: 93bf2475cc30caffe914f5f6d9c810d89486e955

actuals:
  tokens: 15000   # chars/4 over the realized diff (one test file, 1024 lines)
  tasks: 3
  commits: 3

key-files:
  created:
    - test/features/catalog/presentation/screens/objects_acceptance_states_test.dart
    - .planning/ui-reviews/phase-19/astr-19-25-evidence.md
  modified: []

key-decisions:
  - "No production file changed. The audit found gaps only in tests, so every gap was closed with a test (D-09, Phase 18 guardrails)."
  - "A layout defect at 320 wide and 200 percent text (the one-status bodies of Objects get less room than their own height at some viewport heights) was recorded, not fixed: the fix is in an owner-finished screen."

requirements-completed: []  # UX-02 stays open: it names nine screens; this plan accepts Objects and object detail only

duration: about 2 h
completed: 2026-12-28
---

# Phase 19 Plan 25: Objects and object detail acceptance Summary

**Objects and object detail now have every applicable state mapped to a named test, the gaps closed with 21 new tests and no production change, a clean token guard, and reviewed captures at phone and 320 width under Red Mode.**

## What was built

- **Task 1 (tracer), e034f4a6, tests only.** The audit (evidence file, section 1) found these uncovered: Objects loading, error and empty at screen level, the `No connection` and `Couldn't search right now` bodies (`CatalogueBodyKind` had no test at all), a whole polar day below the horizon on the detail page and on a row, and the plus 10 night. New tests: polar day on the detail page (scripted whole-day-below through the real typed provider on both today and another date, a day with neither rise nor set, and a 320 / 200 percent case: both cells `--:--`, exactly one info pill, no `NN:NN` text under the cells, no Retry), the same on an Objects row, Objects loading (category list and Popular), error (list and Popular), empty, data, offline and unavailable, and the night-keyed visibility (plus 10 rated from the same sample set Home reads; plus 10 beyond the retained forecast keeps `Clouds not included` and never today's 95 percent cloud; a change of night or place shows `Checking visibility` in the first frame, never the earlier tag). Tracer gate: the verify (analyze, test of `test/features/catalog/presentation`, token guard) was re-run end to end before expansion and passed. `git show --stat --format= HEAD` of the task commit lists one path, under `test/`; nothing under `lib/`.
- **Task 2, 931e3131, tests only.** The audit of narrow and large-text coverage found the list row with its verdict slot and the whole object page (long title, guidance card with a long note, cells) unpinned at 320 and 200 percent. Two tests added; both pass with no production change.
- **Task 3, 93bf2475, tests only.** An opt-in capture group (skipped unless `ASTR_CAPTURE_DIR` is set, the project's existing pattern) draws the real screens in the unreachable states at 390 and 320, plain and under Red Mode. 48 widget-rendered PNGs plus four native simulator PNGs were written under `.planning/ui-reviews/phase-19/` (the PNGs are gitignored; the evidence file is committed with this summary).

## Verification (real results)

- `flutter analyze` of the new test: No issues found. `flutter analyze lib/features/catalog/presentation`: 25 infos, none in a file this plan touched, 0 errors.
- Token guard command from the plan: no output (exit 1), run at the start and again at the end.
- `flutter test --no-pub test/features/catalog/presentation`: 355 passed before, 374 after Task 1; `test/features/catalog`: 1515 passed, 17 skipped in each of three runs.
- Whole repository `flutter test --no-pub`: 4298 passed, 38 skipped, 1 failed.
- Mutation checks, each reverted (`git status` clean): the polar tests fail when the polar words are changed; the same-frame tests fail when the verdict read keeps its previous value on reload. Removing only the `snapshot.key != skyKey` guard in `catalogue_visibility_provider.dart` did not fail anything (a second layer gives the same first-frame pending), so that guard is not independently pinned.

### Flaky tests

- `test/features/dashboard/presentation/providers/input_recovery_provider_test.dart`, "inputRecoveryProvider weather that failed offline recovers by itself when the connection returns" (null check at line 357): failed once in the full run, passed in four isolated runs. Unrelated to this plan.
- One run of `flutter test test/features/catalog` reported 4 failures; I ran it with the progress reporter and did not capture the names, and three later runs (expanded reporter) were all green. I do not know which four tests they were.

## Looking at the running app (CLAUDE.md)

The full app would call the production Worker, so I drew the real `CatalogScreen` and `ObjectDetailScreen` from fixtures through a temporary entry point outside `lib` (deleted, never committed) on the iPhone 17 Pro simulator, UDID `AFE4A784-B300-4835-9042-C6F733A02EE2`. Red Mode was the app's `RedModeOverlay` widget wrapped around the screen, not the Settings switch. Native captures (also local only): `astr-19-25-objects-data-phone-sim.png`, `...-sim-red.png`, `astr-19-25-detail-data-phone-sim.png`, `...-sim-red.png`. They match the Phase 18 look and every verdict pill reads by its word under Red Mode. Widget-rendered captures are labelled as such in the evidence file; those I opened (objects data, offline, error, narrow Red Mode data, polar, error, stale) read as intended.

**Not looked at:** the object page below its first screen in the running app, the narrow width on the simulator, the state screens on the simulator, the Settings Red Mode switch, the keyboard, any device, TalkBack, VoiceOver; 36 of the 48 widget-rendered captures were generated but not individually opened.

## Deviations from Plan

None to the plan's tasks; no production code was touched. Worth stating: Task 3 added the capture group to the test file (a file under `test/`), so the Task 3 commit is a test commit, not an evidence-only commit.

### Deferred, reported to the owner

- **Layout defect, not fixed.** At 320 wide and 200 percent text, Objects' centred one-status bodies (`No connection`, `Couldn't search right now`, `No results found`, and by the same code the spinner) get less vertical room than their own height at some viewport heights (probe: overflow at 700, none at 568, 844, 1000, 1200). Release builds do not draw the stripe. The fix is in `_inView` of `lib/features/catalog/presentation/screens/catalog_screen.dart`, an owner-finished screen, so it was left. Details in the evidence file, section 4.

## Known Stubs

None.

## Threat Flags

None. T-19-30: captures use a fixed test location (Delhi coordinates, Longyearbyen) and the evidence folder is under `.planning`, never staged in an app commit. T-19-SC: nothing installed.

## Notes for later plans

- `objects_acceptance_states_test.dart` exports nothing; it reuses `VisibilityRig` from `catalogue_visibility_provider_test.dart`, `FixedDetail` and `placedAt` from `object_detail_screen_test.dart`, `ObjectSky` and `computedDay` from `object_input_state_test.dart`.
- The commits were made on `main` as the orchestrator directed (sequential, worktrees disabled); `git.base-branch --is-protected main` reports true, which the executor's pre-commit assertion would normally halt on.

## Self-Check: PASSED

Created files present (`objects_acceptance_states_test.dart`, the evidence file, this summary); commits e034f4a6, 931e3131 and 93bf2475 are ancestors of HEAD; the temporary fixture directory is gone.
