---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "37"
subsystem: ui
tags: [flutter, riverpod, add-location, terms, toast, owner-decisions, ux-02]
requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: gap 2 of 19-VERIFICATION.md (UX-02), plans 19-27 and 19-28 evidence
provides:
  - Five owner rows GAP2-3.3, GAP2-3.4, GAP2-3.6, GAP2-3.8A, GAP2-3.8B in 19-OWNER-DECISIONS.md
  - Add location says "No results found" or "Couldn't search right now" for a search with no match or a failed search
  - Terms shows the error toast "Couldn’t save your answer. Try again." when the answer cannot be saved, consent stays not given
  - The Splash row of the UI contract corrected to agree with the documented screen
affects: [19-38, 19-39, 19-40, 19-41]
actuals:
  tokens: 31000
  tasks: 3
  commits: 6
plan_head_before: bfbca9a4555fdb3a052d72924b6c04d0d3344d42
plan_head_after: 24d28f97fd7d323680683cbdc53db9198d28f8d0
commits: 6
tech-stack:
  added: []
  patterns:
    - "A search generation number drops late answers of older searches"
    - "A notifier action returns the Either of the write and the screen folds the Left into showAstrToast"
key-files:
  created: []
  modified:
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-UI-SPEC.md
    - lib/features/profile/presentation/screens/add_location_screen.dart
    - lib/features/profile/presentation/screens/tos_screen.dart
    - lib/features/profile/presentation/providers/tos_provider.dart
    - lib/features/profile/presentation/providers/tos_provider.g.dart
    - test/features/profile/presentation/screens/locations_states_test.dart
    - test/features/profile/presentation/screens/tos_screen_test.dart
    - test/features/splash/presentation/splash_terms_states_test.dart
    - test/app/router/startup_routing_test.dart
    - website/content/components/toast.mdx
key-decisions:
  - "GAP2-3.6 q3-same-words: Add location uses the two sentences Objects already uses; offline and a server error read the same because the geocoding repository folds every failure into one kind"
  - "GAP2-3.8A q4-toast: a failed write of consent shows the error toast with the proposed sentence; GAP2-3.8B: Splash stays as documented and the checklist row is corrected to n/a"
requirements-completed: [UX-02]
status: complete
---

# Phase 19 Plan 37: Owner gate, Add location outcomes and Terms failed write Summary

The owner answered findings 3.3, 3.4, 3.6 and 3.8 once; Add location now tells a failed search from a search with no match, and Terms tells the person when the answer could not be saved without ever recording consent.

## Owner answers and branches taken

All four answers were given through the orchestrator's question dialog on 2026-12-29, each the recommended option. Every row is in `19-OWNER-DECISIONS.md` (commit 754b7dd4); no earlier row changed.

| Row | Answer | Branch in this plan |
| --- | --- | --- |
| GAP2-3.3 | q1-two-rows: SUNRISE, SUNSET over MOONRISE, MOONSET when a label does not fit | Not built here; recorded for plan 19-38/19-40, which read the row |
| GAP2-3.4 | q2-stack: VISIBILITY card above MOON card, full width, as tall as the words need, when too narrow or text enlarged | Not built here; recorded for the plans that read the row |
| GAP2-3.6 | q3-same-words: "No results found" / "Couldn't search right now" | Task 2 branch same-words |
| GAP2-3.8A | q4-toast: "Couldn’t save your answer. Try again." | Task 3 branch toast |
| GAP2-3.8B | q4-toast: Splash stays as documented | Task 3 Splash branch keep |

## Accomplishments

- Task 1 (decision): five rows committed (754b7dd4).
- Task 2 (tracer): `_AddLocationScreenState` keeps a private outcome (none, no match, failed) and a generation number. A late older answer changes nothing, in the answer, the catch and the finally. Clearing the field clears results, outcome and the running search at once; typing removes a shown outcome at once; selecting a result clears outcome and any running search. One `AstrStatus` (kind empty, or unavailable) is drawn where "Searching" is drawn; no detail, no Retry, no pill. Commit a42e28f4. Looked at on the iPhone 17 Pro simulator (UDID AFE4A784-B300-4835-9042-C6F733A02EE2) through a temporary entry point with a fake geocoding repository: no match, failed and searching all read correctly with manual entry offered. The entry point was deleted and never committed.
- Task 3 (TDD): RED fec827d6 (two tests failed on the missing toast, for the right reason), GREEN 34a70e96. `TosNotifier.accept()` returns `Future<Either<Failure, void>>`; state becomes true only for a Right. `I Agree` shows `showAstrToast(..., kind: AstrToastKind.error)` for a Left while `context.mounted`, never the failure text, never navigates. Looked at on the simulator with a failing settings repository (temporary entry point, deleted): the toast reads the owner's sentence and Terms stays. Website commit a65f60ba (toast.mdx names Terms). Planning commit 24d28f97 (UI-SPEC: sentence in the Copywriting Contract, Splash "Stale or offline" cell n/a with reason and date).

## Verification (real results)

- Task 2 command: `flutter test --no-pub test/features/profile` passed (all tests passed); `flutter analyze --no-pub --no-fatal-infos lib/features/profile/presentation/screens/add_location_screen.dart` reported 5 info items (always_specify_types at existing lines in the save code, untouched by this plan) and no warning or error. `rg -n "Retry" add_location_screen.dart` returned nothing.
- Task 3 command: `flutter test --no-pub test/features/splash test/features/profile test/app/router test/navigation test/features/catalog/presentation/screens/iss_objects_route_test.dart` exit 0, "All tests passed" (220 passed, 6 skipped opt-in capture tests). `flutter analyze` on tos_screen.dart and tos_provider.dart: one pre-existing info (implementation_imports at tos_provider.dart line 1). Website: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` and `npm run check -- --http prod` all passed (the HTTP check serves the local `next start`; no `next dev` was running).
- `rg -n "failure.message|failure\.toString" tos_screen.dart` returned nothing.
- Not run: the whole-repo `flutter test` and `flutter analyze` (only the plan's commands were run). 320 wide and 200 percent text are covered by widget tests, not by the simulator (it is 402 wide).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] build_runner with a build filter deleted other tracked generated files**
- **Found during:** Task 3
- **Issue:** `dart run build_runner build --build-filter=...tos_provider.g.dart` removed about 33 other tracked `.g.dart`, `.freezed.dart` and `.mocks.dart` files from the working tree.
- **Fix:** restored exactly those deleted files with `git ls-files -d | xargs git checkout --`; `git status` then showed only `tos_provider.g.dart` changed among generated files, as the acceptance criterion requires.
- **Files modified:** none beyond the plan's list
- **Commit:** n/a (working tree only)

**2. [Plan wording] Splash comment**
- The comment in splash_terms_states_test.dart that called the missing Terms error presentation "a finding for the owner" was replaced by the new tests; the Splash comment and the file header now cite GAP2-3.8B and GAP2-3.8A. Included in commit 34a70e96.

**Total deviations:** 1 auto-fixed (Rule 3), 1 wording note. **Impact:** none on scope.

## Authentication Gates

None.

## Known Stubs

None.

## Threat Flags

None. T-19-42 (late older answers) mitigated by the generation number and its tests; T-19-43 (failed write counted as consent) mitigated: state true only for a Right, tests assert consent false and no navigation; T-19-44 mitigated: only fixed sentences are drawn, the failure text goes to `debugPrint` only.

## Flagged assumption

Offline and a server error read the same on Add location ("Couldn't search right now") because the geocoding repository folds every failure into one kind; no edge beyond the outcomes named here is claimed covered.

## Self-Check: PASSED

- Files modified exist (add_location_screen.dart, tos_screen.dart, tos_provider.dart and .g.dart, the four test files, toast.mdx, 19-UI-SPEC.md, 19-OWNER-DECISIONS.md); no `probe_tmp` directory remains and `git status` shows no temporary entry point.
- Commits present: 754b7dd4, a42e28f4, fec827d6, 34a70e96, a65f60ba, 24d28f97 (measured count 6 from the ledger base bfbca9a4).
