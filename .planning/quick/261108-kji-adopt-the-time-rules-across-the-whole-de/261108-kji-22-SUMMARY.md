---
phase: quick-261108-kji
plan: "22"
subsystem: design-system-flutter-verification
tags: [flutter, gate, parity, scan, D-02, D-04]
requires: ["21"]
provides:
  - Final Flutter gate on the finished tree (1355 analyzer findings, 1445 passed, 12 skipped, 0 failing)
  - motion/parity.md, web and Dart parity for all 31 motion map rows
  - motion/screens-outside-scope.md, the read-only scan of lib/ outside the design components
affects: []
key-files:
  created:
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/parity.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/motion/screens-outside-scope.md
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/baseline/flutter-after-dart.txt
    - .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/baseline/gate-t221.txt
decisions:
  - "The two DIFFERENT parity rows (M-005 thumb colour, M-012 sheet and dialog) are not transcription slips, so they were not fixed and are reported to the orchestrator"
status: complete
requirements: [D-02, D-04]
commits: 0
plan_head_before: 8dce6efb184dce694d7a614388c38d99b9e7162a
plan_head_after: 8dce6efb184dce694d7a614388c38d99b9e7162a
actuals:
  tokens: 0
  tasks: 2
  commits: 0
---

# Phase quick-261108-kji Plan 22: Flutter final gate, parity and screens scan Summary

The final Flutter gate passes on the finished tree (1355 analyzer findings equal to the baseline, 1445 run, 1445 passed, 12 skipped, 0 failing), the Dart checks and the mirror comparison pass, the parity table shows 29 of 31 map rows equal on web and Flutter with two real differences reported, and the read-only scan lists what the screens still carry. No repository file was changed and nothing was committed.

## What ran

| Check | Result |
| --- | --- |
| Precondition `check-map.py --no-open` | OK (no OPEN row, owner signature matches) |
| `bash $G_FLUTTER` into `baseline/flutter-after-dart.txt` | `RESULT: flutter gates passed`: 1355 analyzer findings (baseline 1355), 1445 run, 1445 passed, 12 skipped, 0 failing |
| `flutter test test/core/design` | 284 tests, all passed |
| `dart-motion` on all 16 `website/content/flutter/*.dart` | ok on all; `astr_feedback.dart` has the 4 marked exceptions (toast reading time); `astr_time.dart` is the token home |
| `cmp` of every `website/content/flutter/astr_*.dart` against `lib/core/design/` | 16 of 16 byte-identical |
| `css-motion` and `css-braces` on `app-ui.css`, `docs.css`, `styles.css` (`scale.css` is the token home) | ok |
| `bash $POST flutter t221` (second full gate run into `baseline/gate-t221.txt`) | all checks passed: gate ok, Flutter tree clean, owner-check ok (index empty, owner untracked file intact) |
| `git status -- lib test website assets` | empty before and after |

## Parity

`motion/parity.md`: one line per map row M-001 to M-031 with the web tokens read from the stylesheets and the Dart names read from `lib/core/design/`. 29 rows OK (including the by-decision static ones: M-006 Dart instant by A-05, M-011 Flutter only by A-09, M-025 to M-031 documentation chrome, web only). Two rows are DIFFERENT:

- **M-005 (thumb colour part only):** the web animates the toggle thumb colour in f21 on orbitOut; the Dart thumb is a plain `Container`, so it changes at once. Track colour and glow are equal. Known since plan 17 (listed in `after17.md`). Not a transcription slip: Dart never animated it and the map row names only F-008 and F-009.
- **M-012 (sheet and dialog):** A-10 (accepted) asks for an explicit Flutter `AnimationStyle` at f55; no Flutter plan consumed the row (plan 18 says it is not in its plan), so `showAstrSheet` and `showAstrDialogResult` still use the framework default. The `dialog.mdx` and `sheet.mdx` Timing sections already say so ("does not use these steps yet"), so the docs match the app but not the signed decision.

## Screens scan (read-only)

`motion/screens-outside-scope.md`. Facts: the router's Home fade (`app_router.dart:98-104`, 300 ms, default curve) is the only motion number outside the design components; `slide_extension.dart` and `fade_extension.dart` are dead code; no caller passes `Icon.png` any more (all three startup paths use `assets/icons/astr/astr-mark.png`, `Icon.png` remains only in the launcher-icon config in `pubspec.yaml`); `AstrStartupHandoff`, `onLeaving`, `AstrSpinnerShape.logo` and `AstrCloudBar.compact` have no caller in `lib/`; the ring spinner is used directly in `forecast_screen.dart:211` and indirectly through every `AstrStatus` loading state; stale doc comments remain in `bootstrap.dart:155`, `splash_screen.dart:35` ("as the launcher uses it") and `splash_screen.dart:10` ("replaces the star").

## Artifact cleanup

My separate `flutter test test/core/design` run left `build/native_assets`, `build/test_cache` and `build/unit_test_assets`; they were not in the baseline listing (the baseline recording run removed exactly those three) and were deleted. The gate runs remove their own artifacts (the second gate run printed the same three removals). `build/app` and the `.dart_tool` entries pre-date this task and were left. Free disk at the end: 13383172 KiB (about 13 GiB, floor 2 GiB for the Flutter gate).

## Deviations from Plan

The plan's verify line contains `! grep -q DIFFERENT motion/parity.md`. That check would fail, correctly, because the table carries two real DIFFERENT rows (M-005 thumb colour, M-012). Every other verify step passes (gate, `cmp`, `dart-motion`, `$POST flutter t221`, non-empty parity, Flutter tree clean). Per the plan, a DIFFERENT row that is not a transcription slip is left listed for the orchestrator, so no fix commit was made.

No other deviations: plan executed as written otherwise.

## Known Stubs

None created or touched (no repository file changed).

## Threat Flags

None.

## Self-Check: PASSED

Created files exist (parity.md, screens-outside-scope.md, flutter-after-dart.txt, gate-t221.txt); no commits were made, HEAD is still 8dce6ef; `git status -- lib test website assets` is empty and the index is empty.
