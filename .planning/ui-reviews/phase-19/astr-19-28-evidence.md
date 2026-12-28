# Plan 19-28 evidence: Splash and Terms acceptance (UX-02, D-09)

Date: 2026-12-28. No production file changed. Everything is tests and this file. No copy, colour, pill, size or one-off widget was added; no `dart format` was run.

Test files: `SS` = `test/features/splash/presentation/splash_screen_test.dart` (11 earlier tests), `TS` = `test/features/profile/presentation/screens/tos_screen_test.dart` (2 earlier tests), `NEW` = `test/features/splash/presentation/splash_terms_states_test.dart` (added by this plan, 14 tests plus 2 opt-in capture tests).

## 1. Splash: state-to-test table

| State | Status | Covering test |
|---|---|---|
| Loading, with a named stage | applicable | SS "<stage> shows ... and no loader" (one test per stage); NEW "loading with a named stage shows only that stage, never a pill, a loader or a second line" (wordmark plus the one stage name, no status, no pill) |
| Loading, with no stage | applicable | SS "with no running stage only the brand shows ..."; NEW "loading with no stage is the brand alone: no message, no status, no Retry" |
| Usable (the stage is not shown once usable) | applicable | NEW "a usable app names nothing ..." (`StartupState.status` is null and no stage text) |
| Nothing timed | applicable | SS "nothing timed: the message never changes on its own"; NEW error-with-Retry test pumps 5 s and Retry still fired once |
| Stale or offline | applicable, no presentation | NEW "stale or offline: an optional failure (a limitation) names nothing on Splash". **Finding 1.** |
| Error with Retry | applicable | SS "a critical failure shows the shared error status and Retry"; NEW "error with Retry: the shared error status with the existing message, and one Retry that fires once" |
| Error without Retry | applicable | SS "a failure without a recovery offers no futile Retry"; NEW "error without Retry: the same message and no Retry ..." |
| A failure never finishes the exit | applicable | SS "a failure never finishes, even when ready" |
| 320 wide (OPEN-10) and 200 percent text | applicable | NEW two tests (1.0x and 2.0x): loading stage and the failure with Retry, `takeException` is null, text and Retry found |
| Data | not applicable | Splash shows no data; it ends when the app is usable. |
| Empty | not applicable | Nothing is listed. |
| Polar or no night | not applicable | Nothing on the screen is tied to a night or a place. |

## 2. Terms: state-to-test table

| State | Status | Covering test |
|---|---|---|
| Data | applicable | TS "ToSScreen renders correctly"; NEW "data: the heading, the consent text and I Agree, and nothing else to tap" (exact consent text, exactly one `AstrGlassButton`, no status, no pill) |
| Accept only by I Agree, once per tap | applicable | TS "consent is accepted only by the Agree action"; NEW "looking at, tapping or scrolling the text never accepts; one tap on I Agree accepts once" (T-19-33) |
| Successful accept | applicable | NEW "the contrast: a successful accept records consent once through the notifier" (real `TosNotifier`, fake repository: one write, state true) |
| Error (failed accept) | applicable, no presentation | NEW "error: a failed accept neither throws nor navigates and consent stays not given" (real `TosNotifier`, a repository returning `Left(CacheFailure)`, a real GoRouter: one write attempted, no exception, state stays false, still on Terms, no `AstrStatus`, `AstrPill` or `SnackBar`). **Finding 2.** |
| 320 wide and 200 percent text | applicable | NEW two tests (1.0x and 2.0x): no overflow, one vertical `SingleChildScrollView`, I Agree scrolls into view inside 0..320 and one tap accepts once |
| Loading | not applicable | The text is fixed and the screen reads no stored value to draw. |
| Stale or offline | not applicable | Nothing is fetched or saved copy. |
| Empty | not applicable | Nothing is listed. |
| Polar or no night | not applicable | Nothing on the screen is tied to a night or a place. |

## 3. Findings for the owner (not changed, nothing invented)

1. **Splash has no stale or offline presentation.** The UI-SPEC lists Splash stale or offline as an applicable state, but the screen only names the running stage; offline changes only which stage is running (for example "Finding your location"). An optional failure (`StartupLimitation.skyData`) makes Splash read exactly as without it, by design (the affected sections explain themselves). The test pins that nothing is added.
2. **Terms has no error presentation.** A failed write of consent is swallowed by `TosNotifier.accept` (its own comment says so): the tap does nothing visible, consent stays not given, and the user stays on Terms with no word about why. No status, pill or toast was added. The owner may want one short line.
3. Observation: under Red Mode the filled `I Agree` button reads as dark text on a dark red fill, the dimmest control in the set (legible in the captures, the word is there). It is the shared `AstrGlassButton` filled variant, so not changed here.

## 4. Token guard (Matrix B)

```
rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" lib/features/splash/presentation lib/features/profile/presentation/screens/tos_screen.dart --glob '!*.g.dart' --glob '!*.freezed.dart'
```

Result: no output, exit status 1 (no match). `flutter test test/core/design/token_guard_test.dart`: 5 passed.

## 5. Looking at the screens (Matrix C and D)

Running app: the real app starts by calling production services, which is forbidden here, so the real `SplashScreen` and `ToSScreen` were drawn from fixed states by a temporary entry point in a temporary directory in the repository (deleted, never committed; `git status` clean afterwards), on the iPhone 17 Pro simulator selected by UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share the name), launched with `flutter run -t`, the scene switched through a file. Red Mode there is the app's own `RedModeOverlay` around the screen, not the Settings switch. This is a fixture of the real widgets, not the real cold start of the app: the stage shown is a chosen `StartupState`, not the real one, and Terms is shown with a fake notifier (nothing is written). The PNGs are gitignored and exist locally only.

Native simulator captures (402 wide), each plain and `-red`:

- `astr-19-28-splash-loading-phone-sim[-red].png`
- `astr-19-28-splash-error-retry-phone-sim[-red].png`
- `astr-19-28-splash-error-noretry-phone-sim[-red].png`
- `astr-19-28-terms-phone-sim[-red].png`

Widget-rendered captures (labelled widget-rendered: real fonts, fake sources, drawn through a `RepaintBoundary` inside `tester.runAsync`; not a device and not the running app), phone width 390 and narrow width 320, each plain and under Red Mode (`-phone`, `-phone-red`, `-narrow`, `-narrow-red`), written by `ASTR_CAPTURE_DIR=... flutter test ... --plain-name "evidence captures"`:

- `astr-19-28-splash-loading-<width>[-red].png`
- `astr-19-28-splash-error-retry-<width>[-red].png`
- `astr-19-28-splash-error-noretry-<width>[-red].png`
- `astr-19-28-terms-data-<width>[-red].png`

16 files. Total 24 captures.

Looked at (opened): native splash-loading plain, native splash-error-retry red, native terms plain and red; widget-rendered splash-loading-phone, splash-loading-narrow-red, splash-error-retry-narrow-red, splash-error-noretry-phone-red, terms-data-phone, terms-data-narrow-red.

Seen: Splash shows the mark, the wordmark `Astr` and, under the wordmark, `Loading sky data` in the muted role, centred and unclipped, with the soft glow behind the mark. A failure replaces the stage with a `!` mark, `Astr couldn’t start. Try again.` and, when Retry is given, a pill-shaped `Retry` button; without Retry the same message and no button. Terms shows a glass card with `Terms of Service`, the two consent sentences and the filled `I Agree` button, centred; at 320 wide the sentences wrap onto more lines and everything stays inside the card. No clipped text or overflow in any opened image. Under Red Mode every state reads by its words (the title, the message, the `!` mark, the Retry and I Agree labels are all present); the Retry button's border and fill are very dim, and `I Agree` is dark text on a dark red fill (finding 3). The loading and error states are told apart by the `!` mark and the words, not by colour.

Not individually opened (generated by the same code): the other widget-rendered captures and the other native captures. Not looked at: the real cold start of the app (production), the real Terms accept writing to the stored settings, the narrow width natively (the simulator cannot be resized), a physical device, TalkBack, VoiceOver, the Settings switch driving Red Mode.

## 6. Defects

None found; no production file, design-system file or website file changed, so no website commit.

## 7. Commands and results

| Command | Result |
|---|---|
| `flutter test --no-pub test/features/splash/presentation/splash_terms_states_test.dart --reporter expanded` | 14 passed, 2 skipped (the opt-in capture group), 0 failed |
| `flutter test --no-pub test/features/splash test/features/profile/presentation/screens/tos_screen_test.dart` | 55 passed, 2 skipped, 0 failed |
| `flutter analyze test/features/splash/presentation/splash_terms_states_test.dart` | info-level style lints only (missing type annotations, directive order); no warning or error after removing one unused import |
| `flutter analyze lib/features/splash lib/features/profile` | 236 issues; none in code this plan changed (no production file changed). It includes pre-existing warnings (`strict_raw_type` in `settings_repository.dart` and `settings_provider.dart`, an unused import in `user_locations_provider.dart`); the plan's `flutter analyze ... &&` chain would therefore exit non-zero on the repository as it stood before this plan |
| token guard `rg` | no output, exit 1 |
| whole repository `flutter test --no-pub --reporter expanded` | 4335 passed, 44 skipped, 1 failed: the known flaky `input_recovery_provider_test` "weather that failed offline recovers by itself when the connection returns"; no other failure |
| `git status --short` after the commit | clean |

Checks not run: the whole-repository `flutter analyze` (not part of the plan's verify commands; the folder analyses are listed above), a physical device, TalkBack, VoiceOver (Phase 20); the narrow width natively.
