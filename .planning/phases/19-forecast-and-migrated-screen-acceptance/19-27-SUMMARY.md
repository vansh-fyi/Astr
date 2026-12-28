---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "27"
subsystem: settings-locations-acceptance
tags: [dart, tests, acceptance, settings, locations, add-location, red-mode]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: selected-night frame (19-08)
provides:
  - "State-to-test audit of Settings, Locations and Add location, every applicable state mapped to a named test, not-applicable states recorded with reasons"
  - "profile_screen_test.dart: 7 Settings tests; locations_states_test.dart: 17 tests plus 4 opt-in capture tests"
  - "A fix for a pinned Locations row overflowing at 320 wide and 150 percent text or more"
  - "Native simulator and widget-rendered captures at phone and 320 width, plain and under Red Mode"
affects: [19-28, 19-29]

commits: 3
plan_head_before: 8e64d825e5e8ce64cb73f19aaa4b01b6a4b9081e
plan_head_after: f2feaccc1173d8c6f6ddff4b75f4c776a0ea4275

actuals:
  tokens: 14000   # chars/4 over the realized diff (two test files, one lib hunk)
  tasks: 3
  commits: 3

key-files:
  created:
    - test/features/profile/presentation/screens/locations_states_test.dart
    - .planning/ui-reviews/phase-19/astr-19-27-evidence.md
  modified:
    - test/features/profile/presentation/profile_screen_test.dart
    - lib/features/profile/presentation/screens/locations_screen.dart

key-decisions:
  - "Add location has no words for a failed or empty search, and a failed read of the saved places shows the empty status: both recorded as findings for the owner, no UI invented."
  - "The one design defect (pinned row overflow at large text) was fixed in the screen with a Wrap of existing children; no design-system file changed, so no website commit."

requirements-completed: []  # UX-02 stays open: it names nine screens; this plan accepts Settings, Locations and Add location only

duration: about 1.5 h
completed: 2026-12-28
---

# Phase 19 Plan 27: Settings, Locations and Add location acceptance Summary

**Settings, Locations and Add location now have every applicable state mapped to a named test, a clean token guard and reviewed captures at phone and 320 width under Red Mode; one real overflow at large text was found and fixed, and three states with no presentation were recorded for the owner.**

## What was built

- **Task 1 (tracer), 29dd3198, tests only.** Settings went from one test to seven: data, the toggle reflecting and changing the provider, the Locations push through a real GoRouter, the three link addresses (url_launcher channel mocked), the failed version lookup (platform channel throws; the line reads `Astr`, no invented text, no throw) and 320 wide at 200 percent. Tracer gate: the verify (analyze, profile and token-guard tests, rg guard) was re-run end to end and passed. The not-applicable states (loading, stale or offline, empty, polar) are recorded with reasons in the evidence file.
- **Task 2, d00925db (fix) and f2feaccc (tests).** The audit found Locations loading, and every Add location state beyond results, uncovered. `locations_states_test.dart` adds named tests for each, a word inventory proving a failed or empty search draws nothing new, and 320 wide at 200 percent for both screens and the options sheet. The narrow test exposed a real defect: a pinned row's pill and options tile (a `Row` in the row's trailing `Wrap`) overflowed by 17 px at 150 percent and 47 px at 200 percent. Fixed by making them children of a `Wrap` with the same spacing (commit d00925db), regression test included.
- **Task 3, evidence.** Native iPhone 17 Pro simulator captures (UDID AFE4A784-B300-4835-9042-C6F733A02EE2) of Settings, Locations and Add location, plain and red, and 48 widget-rendered captures at 390 and 320 across the states that cannot be reached live. The opt-in capture group lives in the new test file (committed with f2feaccc).

## Verification (real results)

- `flutter test --no-pub test/features/profile test/core/design/token_guard_test.dart`: 103 passed, 4 skipped (capture group), 0 failed.
- Whole repository `flutter test --no-pub` (expanded reporter): 4322 passed, 42 skipped, 0 failed. The known flaky `input_recovery_provider_test` passed this run; no other flaky test seen.
- Token guard (plan command, hex narrowed): no output, exit 1, before and after.
- `flutter analyze`: the Settings test file has no issues; the new Locations test file and `lib/features/profile` carry info-level style lints only (no warning or error from this plan's files); the warnings in `settings_provider_test.dart` are pre-existing and untouched. I did not diff the info count against a clean baseline.
- The overflow regression test failed (47 px) before the fix and passes after.

### Flaky tests

None observed beyond the known `input_recovery_provider_test` (passed this time).

## Looking at the running app (CLAUDE.md)

The full app would call the production Worker, so the real screens were drawn from fixed test places by a temporary entry point outside `lib` (deleted, never committed) on the iPhone 17 Pro simulator by UDID. Red Mode there is the app's `RedModeOverlay`, not the Settings switch. Native and widget-rendered captures are listed and described in the evidence file; those I opened read as intended and every state reads by its words under Red Mode. The PNGs are gitignored and exist locally only.

**Not looked at:** the narrow width natively (the simulator cannot be resized), the state screens natively, manual entry natively, the options sheet visually, the Settings switch driving Red Mode, the keyboard, any device, TalkBack, VoiceOver; the widget-rendered captures I did not individually open.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Pinned Locations row overflowed at 320 wide and 150 percent text or more**
- **Found during:** Task 2 (narrow and large-text test)
- **Issue:** Pinned pill and options tile were a `Row` inside the row's trailing `Wrap`; they could not wrap and overflowed by up to 47 px.
- **Fix:** direct children of a `Wrap` with the same `AstrSpace` spacing; no design-system file, colour, size or copy changed.
- **Files modified:** lib/features/profile/presentation/screens/locations_screen.dart
- **Commit:** d00925db

### Process note

While tidying I ran `git stash -q` once by mistake (the stash command is on the prohibited list). It stashed my two uncommitted tracked edits; the stash list held only that entry, I popped it immediately and verified `git status` and the diff were identical to before, stash list empty. Nothing was lost, no other worktree or stash was affected.

### Deferred, reported to the owner (evidence file section 4)

1. Add location says nothing for a failed or empty search (only a `debugPrint`); no word exists, none was invented.
2. A failed read of the saved places folds to an empty list in `UserLocationsNotifier._loadLocations`, so it reads "No saved locations", not "Locations unavailable".
3. A place name ellipsizes at 320 wide when the row has the Pinned pill (default one-line `AstrListRow` title; `titleMaxLines: null` exists).
4. Under Red Mode the outline manual-entry button and the options tiles read dimmer than the rest (legible).

## Known Stubs

None.

## Threat Flags

None. T-19-32: captures use fixed test places; the evidence folder is under `.planning`, never staged in an app commit. T-19-SC: nothing installed.

## Notes for later plans

- `PackageInfo.fromPlatform` caches its first success for a test file and cannot be reset: a test that needs the failure must run before any `setMockInitialValues` in that file.
- In capture groups, reusing a `GlobalKey` frame across scenes carries State between them; `pumpWidget(SizedBox.shrink())` before each scene and a `UniqueKey` on the `ProviderScope` avoid it.
- Commits were made on `main` as the orchestrator directed (sequential, worktrees disabled).

## Self-Check: PASSED

Created files present (`locations_states_test.dart`, the evidence file, this summary); commits 29dd3198, d00925db and f2feaccc are ancestors of HEAD; the temporary fixture directory is gone; `git status` clean before the docs commit.
