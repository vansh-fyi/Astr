# Phase 10 reconciliation and evidence

Updated 2026-11-01. This ledger separates implementation, automated checks and visual/device acceptance. It is not a release qualification claim.

## Current baseline

JPL DE442s is active; Swiss Ephemeris is removed. Fourteen design-system migration plans were completed at `89bc56f`. That migration's 887 passing tests, 12 skips and zero analysis errors are historical evidence, not a new full-suite run. Shared observer selection, observing-night handling and weather/zone envelopes already exist. Phase 10 extends remaining consumers from that baseline. Mobile visual acceptance remains open in `.planning/WINDOWS.md` entry 1; physical-device release qualification belongs to Phase 20.

The working tree contains an owner-authored documentation/component pass, including untracked React primitives, component pages/routes and source-manifest changes. These are authored sources, not generated junk. Preserve them; their presence is not acceptance of the entire pass. Science/model/corpus completion is not implied by presentation tests.

## Plan 10-01 delivery map

| Feature | Authoritative page | Actual React/CSS | Canonical Flutter and app | Runtime/source mirror | States and evidence |
| --- | --- | --- | --- | --- | --- |
| Cloud value | `website/content/components/cloud-bar.mdx` | `AppCloudBar` in `app-widgets.tsx`; `.app-spinner`, error-track and Retry roles in `app-ui.css`; working cloud-bar playground | `website/content/flutter/astr_widgets.dart` → byte-identical `lib/core/design/astr_widgets.dart` | `ConditionsCard` and `weather_provider.dart`; generated copies in `website/content/source/` | Measured data, genuine 0%, pending new input, local error; 28 focused widget/mirror/Red Mode tests pass |
| Scientific input guard | This ledger and `runtime-contracts.md` | Component receives a value/state; no PWA data service introduced | `ObserverInputKey` / `CurrentInput<T>` in `lib/core/providers/observer_input_provider.dart` | Registered in source manifest and copied by sync | First B frame removes A; late A cannot appear under B; matching-input refresh stays quiet |
| Baseline and platform inventory | This ledger, `runtime-contracts.md`, `session-handoff.md` | No new account or submission UI | No account or signing changes | Separate scoped nonwebsite and website commits | Official prerequisites below; account-specific access remains unknown |

`ObserverInputKey` contains `latitude`, `longitude`, `model`, optional `instant`, `intervalEnd` and `identity`. `fromContext` converts supplied times to UTC. Include only relevant scientific dependencies: location-only/identity-only facts need not change with time. Hourly weather uses `weather-hour-v1` and the start of the selected UTC hour; name resolution and ordinary minute ticks do not invalidate that hour. This model identifier versions the presentation calculation, not the upstream dataset.

`CurrentInput<T>` has `pending(key)`, `ready(key, value)` and `failed(key, error)` constructors; exposes `key`, `value`, `error`, `isLoading`, `hasValue`, `hasError`; `forKey(current)` returns pending unless the non-null key matches. It does not replace `DataEnvelope` or remove repository provenance. `weatherInputResultProvider` captures the key before awaiting `weatherProvider.future`; `weatherInputStateProvider` compares it with the current synchronous key before retention. Other consumers are intentionally unchanged until their later Phase 10 plans.

The unavailable message now groups the existing CupertinoIcons.info_circle with its text. Icon size is f13; icon→message spacing is f8, and the pair→Retry gap is f21. The tighter inner spacing and skipped Fibonacci step between groups distinguish related information from the recovery action. The icon is decorative because the factual text supplies the meaning. Web uses the exact U+F44C outline extracted from the already-installed cupertino_icons1.0.8 font via CoreText, centred/y-flipped into the shared 24-unit Glyph registry; no new glyph, font or dependency was installed. Source/font SHA-256 and full MIT attribution are in NOTICE and website/public/licenses/cupertino-icons.txt.

The cloud APIs accept null when loading/unavailable; a data value is a measured percentage. Loading removes the proportional fill immediately and uses the shared AstrSpinner/AppSpinner ring with accessible “Loading” semantics, held still under reduced motion. Owner tracer feedback replaces the initial cloud-only skeleton. On failure the empty track stays visible at m2, with a factual problem in AstrRoles.muted and an inline underlined Retry in AstrRoles.text; red is reserved for critical errors. The shared cloud API accepts onRetry; the composite accepts onCloudRetry. Retry has natural inline text geometry: no button box, minimum layout size, padding or filled hover/pressed chrome. Text/focus/disabled states remain. Web expands the transparent pointer area without layout; Flutter uses its existing semantic/keyboard pressable with the natural inline footprint because AstrHitTarget would enlarge layout. Layout tests prove equal Data/Loading/Error height where text fits; long messages may wrap naturally. The app invokes WeatherNotifier.refresh, issues another repository fetch, shows loading while no valid value exists and reveals recovery without a popup. Ordinary refreshes do not add Updating/stale notices. The API/playground/examples and source tabs describe the implementation above.

## Fresh verification — 2026-11-01

| Check | Actual result | Evidence |
| --- | --- | --- |
| Focused Flutter tests | 28 passed, no failures/skips | `/tmp/10-01-info-green.log`: ConditionsCard, Astr widgets, token mirrors and existing Red Mode components |
| TDD RED | Real first-B-frame assertion failed on retained A=25%; RED committed `6773fb2` | Full TAP record persists in `.planning/phases/10-current-baseline-and-runtime-consistency/10-01-red-evidence.json`; GSD classifier returned RED_EVIDENCE_OK; the TAP adapter executes the actual Flutter target |
| Focused Flutter analysis | Four pre-existing info findings, zero errors and zero introduced findings | `/tmp/10-01-info-analysis.log`; comparison at pre-production `6773fb2` in `/tmp/10-01-baseline-analysis.log` with identical lint configuration |
| Whole lib/test analysis | 1,356 findings, zero errors; broad existing lint debt remains | `/tmp/10-01-analysis.log`; not a clean-analysis claim |
| TypeScript | Passed using installed compiler | `/tmp/10-01-info-tsc.log` |
| ESLint | Passed | `/tmp/10-01-info-lint.log` |
| webpack build | Passed | `/tmp/10-01-info-webpack.log` |
| Turbopack build | Passed | `/tmp/10-01-info-turbo.log` |
| Static website check | Passed: immutable tokens, source consistency, excerpts and other existing checks | `/tmp/10-01-info-check.log`; root `/tmp/10-01-info-root-check.log` also verifies tracked-font rules unavailable in the scratch copy |
| Production HTTP check | All registered pages return 200; Chrome console and server checks recorded by the required checker | `/tmp/10-01-info-http.log` |
| Source/mirror parity | 47 registered source copies match; canonical/app widgets byte-identical | Sync script, static checks and token-mirror test |
| Whitespace | `git diff --check` passed before scoped commits | Working-tree check, not a claim about uninspected history |

Website verification runs in `/tmp/astr10-01/website` with its own cloned dependencies/build output. It does not build into the owner's `.next`. The production checker owns its server at port 3107; the separate screenshot server uses port 3119. Stop only servers this execution started. Temporary logs/screenshots may disappear after restart; their absence is not a new pass.

## Visual evidence and limits

The original skeleton and red/button-sized Retry screenshots (`/tmp/10-01-cloud-*.png`, `/tmp/10-01-revision-*.png`) are superseded by the owner-directed spinner/error-recovery revision. Current reviewed screenshots: `/tmp/10-01-info-loading-final.png`, `/tmp/10-01-info-desktop-error.png`, `/tmp/10-01-info-narrow-error.png`, `/tmp/10-01-info-text200-error.png`, `/tmp/10-01-info-reduced-loading.png` and `/tmp/10-01-info-focus.png`. Desktop width is 1440, narrow width 390. Text-only 200% scaling preserves fixed spacing tokens. `/tmp/10-01-info-visual.json` records the shared 13×13 spinner, visible dimmed empty error track, natural-size grey inline Retry and stable row geometry, keyboard Retry demonstration, reduced-motion stillness and browser errors.

Browser DOM verifies the actual f13 icon, f8 pair gap and f21 action gap. Browser layout measurement: Data, Loading and Error each measure 75.203125 high at the fitting desktop width, including when Retry is removed. Retry itself measures 31×23, with no painted background; its web pseudo-element expands pointer interaction to 55×55 without layout. Pointer activation just outside the visible text and keyboard Enter both recover the example. A fresh loading capture after fonts.ready and two animation frames (`info-loading-final.png`) resolves the earlier screenshot artifact; the reviewed image includes all page/nav text.

Flutter coverage uses the real WeatherNotifier with a controlled repository: timeout → Retry → second repository fetch → pending spinner → measured 0%. The existing A→B/late-A and quiet same-input refresh tests still pass. Shared error/Retry is tested at narrow width and 200% text under the actual Red Mode overlay; loading semantics and reduced motion are covered too. These tests are not a live Red Mode visual screenshot or physical-device acceptance.

**Open:** live simulator first-frame selection behaviour, live Red Mode visual review and owner mobile visual acceptance were not run. No physical Android/iOS model or hardware has been observed. No new release timing, memory, scientific accuracy or signing qualification is claimed. The app-wide full test suite was not rerun for this slice. In-scope design improvements remain part of verify-work in the same session with corresponding docs/code/checks; no separate fix-planning cycle is introduced.

## Early platform and testing prerequisites

Official sources checked 2026-10-31; inventory recorded 2026-11-01. These are public prerequisites, not evidence of this owner's accounts.

| Platform | Public prerequisites | Account-specific facts |
| --- | --- | --- |
| Apple | Apple Account with two-factor authentication; legal majority; legal identity/contact details. Organisation enrolment additionally requires legal-entity/authority checks and D-U-N-S where applicable. [Apple enrolment](https://developer.apple.com/programs/enroll/) | Account, membership, organisation/individual type, permissions, verified identity, App Store Connect app/signing access and supported test devices: unknown |
| Google Play | Google Account; age 18 or older; developer agreement; one-time USD 25 registration; personal/organisation account and identity verification. New personal developers also verify access to an Android device through the Play Console mobile app. [Play registration](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en) | Account access/type/creation date, completed identity/device verification, Play Console permissions and Android device models: unknown |
| Google personal-account production access | For personal accounts created after 2023-11-13: closed test with at least 12 testers continuously opted in for 14 days, followed by an application for production access. This is not automatic production approval or a universal rule for every account date/type. [Testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) | Applicability, tester pool, opt-in duration, testing feedback and production access: unknown |

No secrets requested or recorded. No accounts created, messages sent, access inferred, deployments made or submissions attempted. Account/testing unknowns do not block this local runtime slice; they remain prerequisites for later release work.

## Plan 10-02 — acquisition and local recovery, 2026-11-01

Device acquisition now preserves disabled-services, permission (including
permanent denial), timeout and unrelated provider causes through smart launch.
The injectable `LocationPlatform` retains the native position time limit after
the OS permission future; named prompt entry/exit hooks bracket that future.
Zone-prefetch errors after a valid fix remain partial launch success.

`observerAcquisitionProvider` exposes acquisition phase/origin/generation,
separately identified previous place/date/recording time and an optional stored
fix. Manual search remains reachable during acquisition; failed acquisition shows
cause-specific shared Status recovery rather than endless dependent loading.
Retained Riverpod GPS payloads are last-known, never a new current fix. Explicit
retry and fallback preserve manual UTC time. Unknown stored age stays unknown.
Automatic return classification remains the next lifecycle slice.

At 200% text, screenshot review found existing fixed-height action labels could
clip. The additive `AppButton`/`AstrGlassButton.wrapLabel` variant keeps a minimum
f55 height and f8 vertical padding, wrapping the full label without shrinking
type. Shared Status actions and the last-known CTA use it; normal buttons keep
their existing sizing. React playground, button/status pages, canonical Flutter,
app mirrors and the source-backed offline page agree.

- **93 focused Flutter tests passed**, including actual platform prompt-budget
  sequencing, typed causes, manual search navigation during pending acquisition,
  last-known age, retained identity, generation races, wrapping, mirrors and Red
  Mode. `/tmp/10-02-final-green.log`.
- **17-file analysis: 38 infos versus 56 at the baseline**, no introduced
  diagnostics/errors (same lint configuration, normalized file/message counts).
  `/tmp/10-02-final-{baseline-analysis,analysis}.log`. Broader lib/test analysis:
  1,338 findings, zero errors; no clean-analysis claim.
- **All six ordered website checks passed** in `/tmp/astr10-02/website`:
  `/tmp/10-02-accepted-{tsc,lint,webpack,turbo,check,http}.log`. Root static check
  also passed; 58 registered source copies match. A stale owned Next server on
  3107 initially mixed old HTML with new build chunks; after identifying its
  PID/cwd and stopping only that owned orphan, fresh production HTTP and exact
  Chrome checks passed. No hydration suppression or checker changes.
- Four actual widget captures (desktop, narrow, 200% text and Red Mode) passed
  with real fonts and reduced motion: `/tmp/10-02-final-visual.log` and
  `/tmp/10-02-final-{desktop-denied,narrow-timeout,text200-disabled,narrow-red-timeout}.png`.
  At 200%, the sheet scrolls to preserve the complete long place/age and action
  labels. These are widget-rendered evidence, not native OS/device screenshots.
- Native permission/service/timeout and fallback flows remain unrun on live
  Android/iOS simulators or physical devices (WINDOWS entry 3). No physical-device,
  scientific or release qualification is claimed. Metadata remains uncommitted;
  app and website changes are separate scoped commits.

## Plan 10-05 — GPS-off reminder, 2026-11-02

`GpsReminderController` (`gpsReminderProvider`) owns the D-04 to D-06 policy and
`GpsRecoveryHost`, mounted once in `ScaffoldWithNavBar`, presents the shared
`showAstrDialogResult` dialog with the disabled-services copy, glass **Ignore**
then filled **Understood**. Only `LocationServicesDisabledFailure` arms a
reminder, services are checked again before every prompt, one due instant
coalesces missed periods, and nothing runs in the background. Ignore is stored as
`GpsReminderSuppression` under `gps_reminder_v1` and is cleared only by
`explicitCurrentAttempt()`, which `AstrContextNotifier` issues for an
`explicitCurrent` attempt. `MyApp` keeps the controller alive and feeds it
`!isAway` from the shared lifecycle owner. The full policy is in
`runtime-contracts.md`.

New registered sources (manifest and synced copies):
`lib/features/context/data/gps_reminder_store.dart`,
`lib/features/context/presentation/providers/gps_reminder_provider.dart`,
`lib/features/context/presentation/widgets/gps_recovery_host.dart`. Re-synced:
`lib/app/router/scaffold_with_nav_bar.dart`, `lib/my_app.dart`,
`lib/features/context/presentation/providers/astr_context_provider.dart`.

- **Focused tests:** `gps_reminder_test.dart` (18), `gps_recovery_host_test.dart`
  (9) and `astr_feedback_test.dart` pass together (60 tests).
- **Full Flutter suite:** 981 passed, 12 skipped, 0 failed
  (`/tmp/10-05-full-suite.log`). This is a fresh full run.
- **Analysis of the changed files:** no errors or warnings. Three pre-existing
  infos remain in `astr_context_provider.dart`, none introduced.
- **Website, six ordered checks on the committed index** in
  `/tmp/astr10-05-index/website`: tsc, lint, webpack, Turbopack, check and
  check --http prod all passed (`/tmp/10-05-idx-*.log`). The root static check on
  the working tree, including the owner's uncommitted pages, also passed
  (`/tmp/10-05-root-check.log`).
- **Widget captures** with real fonts and reduced motion of the real shell, with
  the dialog over its location recovery at desktop, narrow, 200% text on a short
  screen and Red Mode: `/tmp/10-05-flutter-shell-gps-*.png`. Icon glyphs draw as
  placeholders because the harness does not load the icon font. These are
  widget renders, not device screenshots.
- **Not run:** simulator or device GPS-off, Ignore, Understood and dismissal,
  recovery after enabling services in settings, and an overdue return. `MyApp`'s
  foreground forwarding is covered by reading and analysis only; the controller's
  foreground rules are unit-tested. Phase 20 device qualification remains open.

## Plan 10-07 — real startup readiness, 2026-11-02

`AppBootstrap` (`lib/app/bootstrap.dart`) runs time zones, localization and
storage as required work behind the static native launch screen; a failure shows
`BootstrapHost` with the shared startup Retry, and Retry reruns only unfinished
required steps. Orientation, display tuning and background-sync retirement are
optional and never block. `InitializationNotifier` now publishes `StartupState`
(stage, usable, failed, limitations) from the JPL kernel load and the shared
observer's acquisition; it is usable once the acquisition is terminal and does not
wait for sky data, weather, zones or the smart-launch warm-up. The router is built
once with a refresh listenable on Terms and `usable`; Terms come first; every
terminal location outcome opens the shell's own recovery instead of the forced
add-location screen; a late launch result no longer rebuilds the router or moves
a navigating user (proved RED against the old router: `/catalog` became
`/settings/locations/add`). `SplashScreen` draws `AstrStartup` from state, and
Home's one-shot launch toasts are gone. Full contract in `runtime-contracts.md`.

New registered sources (manifest and synced copies): `lib/main.dart`,
`lib/app/bootstrap.dart`,
`lib/features/splash/presentation/providers/initialization_provider.dart`,
`lib/features/splash/presentation/splash_screen.dart`. Re-synced:
`lib/app/router/app_router.dart`,
`lib/features/splash/domain/services/smart_launch_controller.dart`,
`lib/features/splash/presentation/providers/smart_launch_provider.dart`,
`lib/features/dashboard/presentation/home_screen.dart`.

Loader and native audit (scoped ledger): no Lottie is referenced in `lib/`;
`assets/lottie/loader.json`, `assets/lottie/logo.json` and the `lottie`
dependency are unused and were left in place. The native launch screen is static
and claims no progress, but `flutter_native_splash` in `pubspec.yaml` still points
at the legacy 64 px glyph `assets/img/logo.png`, generated into
`android/app/src/main/res/drawable*/`, `android/app/src/main/res/values*/styles.xml`
and `ios/Runner/Assets.xcassets/LaunchImage.imageset`. It is not the current Astr
icon. Not changed: it needs an owner artwork decision (native size, Android 12
icon mask) and regenerated, device-verified platform resources.

- **Focused tests:** `bootstrap_test.dart` (11), `initialization_provider_test.dart`
  (9), `startup_routing_test.dart` (6), `splash_screen_test.dart` (9), the Home
  no-launch-toast cases (5) and `astr_screen_test.dart` pass.
- **Full Flutter suite:** 1020 passed, 12 skipped, 0 failed
  (`/tmp/10-07-full-suite.log`). Fresh full run.
- **Analysis of the changed files:** no errors or warnings. Remaining infos are
  pre-existing (route builder type annotations in `app_router.dart`, the end of
  `main.dart`, smart-launch imports).
- **Website, six ordered checks** passed on the committed index export
  `/tmp/astr10-07-index/website` (`/tmp/10-07-idx-*.log`) and on the working tree
  copy including the owner's uncommitted pages `/tmp/astr10-07/website`
  (`/tmp/10-07-wt2-*.log`). Page captures: `/tmp/10-07-site-*.png`.
- **Not run:** simulator or device cold and warm starts, the native-to-Flutter
  handoff, a slow or failing initialization, GPS prompt, denial and disabled
  services at startup, reduced motion on device. Phase 20 device qualification
  remains open.
