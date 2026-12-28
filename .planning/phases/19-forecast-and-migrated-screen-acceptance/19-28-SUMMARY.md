---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "28"
subsystem: splash-terms-acceptance
tags: [dart, tests, acceptance, splash, terms, red-mode]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: selected-night frame (19-08)
provides:
  - "State-to-test audit of Splash and Terms, every applicable state mapped to a named test, not-applicable states recorded with reasons"
  - "splash_terms_states_test.dart: 14 tests plus 2 opt-in capture tests"
  - "Native simulator (fixture) and widget-rendered captures at phone and 320 width, plain and under Red Mode"
affects: [19-29]

commits: 1
plan_head_before: 408704952bb814414fb105d28df9ba2221bd035c
plan_head_after: a5c8f7f84c98b555284d7e1744fbfe2288c21afa

actuals:
  tokens: 6000   # chars/4 over the realized diff (one test file; no production file changed)
  tasks: 2
  commits: 1

key-files:
  created:
    - test/features/splash/presentation/splash_terms_states_test.dart
    - .planning/ui-reviews/phase-19/astr-19-28-evidence.md
  modified: []

key-decisions:
  - "Splash has no stale or offline presentation and Terms has no error presentation: both recorded as findings for the owner, no UI invented."
  - "No design defect found, so no production, design-system or website file changed."

requirements-completed: []  # UX-02 stays open: it names nine screens; this plan accepts Splash and Terms only

duration: about 1 h
completed: 2026-12-28
---

# Phase 19 Plan 28: Splash and Terms acceptance Summary

**Splash and Terms now have every applicable state mapped to a named test, a clean token guard, 320 wide and 200 percent text proved without overflow, and reviewed captures at phone and 320 width under Red Mode; two states with no presentation were recorded for the owner and nothing was invented or changed in the app.**

## What was built

- **Task 1 (tracer), a5c8f7f8, tests only.** The audit found Splash's stage-only and brand-alone loading wording, usable state, limitation (stale or offline) and 320 / 200 percent cases, and Terms' exact data, accept-only-by-I-Agree, failed accept and 320 / 200 percent cases uncovered or only incidental. `splash_terms_states_test.dart` adds 14 named tests: for Splash, the stage plus wordmark only (no loader, status or pill), the brand alone, a usable app naming nothing, a limitation naming nothing, error with Retry (one fire, no timer) and without Retry, and loading and failure at 320 wide at 1x and 2x text; for Terms, the exact consent text with one action, looking at, tapping or scrolling the text never accepts and one tap accepts once (T-19-33), a failed write through the real `TosNotifier` and a real GoRouter neither throwing nor navigating nor drawing anything, the successful contrast, and 320 wide at 1x and 2x text scrolling with I Agree reachable. The tracer gate verify (analyze, splash and Terms tests, token guard) was re-run end to end and passed.
- **Task 2, evidence only.** Native simulator captures of the real screens drawn from fixed states, and 16 widget-rendered captures at 390 and 320, plain and red, written by the opt-in capture group in the new test file. Evidence and findings are in `.planning/ui-reviews/phase-19/astr-19-28-evidence.md`.

## Verification (real results)

- `splash_terms_states_test.dart`: 14 passed, 2 skipped (opt-in captures).
- `flutter test --no-pub test/features/splash test/features/profile/presentation/screens/tos_screen_test.dart`: 55 passed, 2 skipped, 0 failed.
- Token guard (plan command): no output, exit 1. `token_guard_test.dart`: 5 passed.
- Whole repository `flutter test --no-pub` (expanded reporter): 4335 passed, 44 skipped, 1 failed: the known flaky `input_recovery_provider_test` "weather that failed offline recovers by itself when the connection returns". No other flaky test seen.
- `flutter analyze` of the new test file: info-level style lints only (one unused import I introduced was removed). `flutter analyze lib/features/splash lib/features/profile`: 236 issues, none from this plan (no production file changed); it includes pre-existing warnings (`strict_raw_type` in `settings_repository.dart`, `settings_provider.dart`; an unused import in `user_locations_provider.dart`). The plan's literal `flutter analyze ... &&` verify chain would exit non-zero on those pre-existing issues; I ran the remaining commands of the chain separately.

## Looking at the running app (CLAUDE.md)

The real app starts by calling production services, so the real `SplashScreen` and `ToSScreen` were drawn from fixed states by a temporary entry point (in a temporary directory, deleted, never committed) on the iPhone 17 Pro simulator by UDID `AFE4A784-B300-4835-9042-C6F733A02EE2`. That is a fixture of the real widgets, not the real cold start. Red Mode there is the app's `RedModeOverlay`, not the Settings switch. The captures I opened read as intended: centred, unclipped, wrapping at 320 wide, every state readable by its words under Red Mode. The PNGs are gitignored and exist locally only.

**Not looked at:** the real cold start of the app, the real Terms accept writing stored consent, the narrow width natively (the simulator cannot be resized), a physical device, TalkBack, VoiceOver, the Settings switch driving Red Mode; the captures I did not individually open (listed in the evidence file).

## Deviations from Plan

None - plan executed as written. Task 2 produced no commit of its own (evidence only, committed with this summary); no design defect was found, so no fix and no website commit.

## Findings for the owner (nothing changed)

1. Splash has no stale or offline presentation: the UI-SPEC marks it applicable, but offline only changes which stage is running, and an optional failure (a limitation) is deliberately not shown on Splash.
2. Terms has no error presentation: a failed write of consent is swallowed in `TosNotifier.accept`, the tap does nothing visible and the user stays on Terms with no word. The owner may want one short line.
3. Under Red Mode the filled `I Agree` button is dark text on a dark red fill, the dimmest control in the set (legible). It is the shared `AstrGlassButton`, so left alone.

## Known Stubs

None.

## Threat Flags

None. T-19-33 mitigated by tests (accept only by I Agree, once per tap, a failed accept neither navigates nor throws). T-19-SC: nothing installed.

## Notes for later plans

- Capture fixtures: a temporary `-t` entry point must live inside the repository so `package:astr` resolves (delete it afterwards); scene switching through a host file read by a timer works on the simulator.
- Commits were made on `main` as the orchestrator directed (sequential, worktrees disabled).

## Self-Check: PASSED

Created files present (`splash_terms_states_test.dart`, the evidence file, this summary); commit a5c8f7f8 is an ancestor of HEAD; the temporary fixture directory is gone; `git status` clean before the docs commit.
