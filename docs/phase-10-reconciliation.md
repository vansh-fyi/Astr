# Phase 10 reconciliation and evidence

## Closeout — 2026-12-02

All 12 plans are complete. The owner confirmed the [Phase 10 simulator checklist](../.planning/phases/10-current-baseline-and-runtime-consistency/10-UAT.md#2026-12-02-simulator-acceptance). This confirmation covers the simulator scenarios. Phase 20 retains physical Android and iOS release qualification. The wider forecast coverage request stays in Phase 19.

- The [Night calendar](../website/content/components/night-calendar.mdx) has a dedicated page with an interactive preview, the actual React and Flutter sources, date-bound and accessibility contracts, and a token table. The component index and navigation link to it.
- The [Nav bar](../website/content/components/nav-bar.mdx) documents the mirrored tab positions and 55 dp touch targets. The [Button](../website/content/components/button.mdx) and [Sheet](../website/content/components/sheet.mdx) pages cover the accessible date label and body inset used by the calendar. The [Dialog](../website/content/components/dialog.mdx) and [Conditions graph](../website/content/components/conditions-graph.mdx) pages record the current recovery and graph behaviour.
- All 17 shared Flutter files match their website versions byte for byte. All 91 source copies match the repository.
- The full Flutter suite passed with 1,515 tests and 12 skips. Analysis was clean across the eight calendar, navigation and shared-control files checked for closeout.
- TypeScript, lint, webpack and Turbopack builds, static docs checks, and production HTTP and console checks passed. The calendar preview opened, moved across a month boundary and selected a date at desktop, phone and narrow widths. The desktop and narrow screenshots were inspected.

Updated 2026-11-02 (plan 10-12). This ledger separates implementation, automated checks and visual/device acceptance. It is not a release qualification claim. Sections run in plan order; the last one, "Plan 10-12", holds the phase closure matrix, the fresh full-suite and analysis results and the page-by-page disposition of the existing documentation pass.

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

Update 2026-11-07 (quick task 261107-vnt): the Lottie files, their asset entry and the
`lottie` dependency are removed, and the native launch screen is regenerated as a plain
`#000B17` ground with no mark, so the two statements above no longer hold. The
platform output is still not device-verified.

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

## Plan 10-12 — baseline reconciliation and phase closure, 2026-11-02

This section closes the Phase 10 evidence for the existing documentation pass and the cross-surface runtime work. It records what was run, what it showed and what was not run. Nothing here is a release, device or scientific qualification. Commits `68fdc79`, `807aadd` and `9aa5fc3` hold the website corrections (the last keeps committed pages independent of uncommitted owner work: it removes the icon tile `onClick` row and a link to an uncommitted page); the runtime documents and this ledger are the root-repository docs commit that follows them.

### Phase evidence matrix

| Requirement | Delivered by | Fresh evidence in this plan | Open (not run, or not decided here) |
| --- | --- | --- | --- |
| DOC-01 | Each plan's website, canonical Flutter, app mirror and source-copy commits; this plan reconciled the existing pass | Six ordered website checks on the exact staged index for each website commit and on a copy of the working tree with the owner's uncommitted pages (below); 87 source copies match their originals; API, token and completeness audit of the component pages (below) | Playground controls were not driven in a browser. No accessibility tree was inspected. Desktop and narrow screenshots exist only for the pages listed under "Page captures" |
| DOC-02 | Per-plan evidence sections; commit audit below | Full Flutter suite and analysis with a baseline comparison; `git diff --check`; commit audit of the 90 commits since `89bc56f` | Every unrun check in the per-plan sections and in `.planning/WINDOWS.md` stays open |
| DOC-03 | This plan: pages, manifest and runtime documents reconciled with the migration | Page-by-page disposition (below); no deleted legacy widget, token alias or source copy was restored | The classification of this requirement is a flagged assumption in the plan; verify-work must assess it, not this ledger |
| RUN-01 | Plans 10-01 to 10-11 | Full suite 1205 passed, 12 skipped, 0 failed. A name search of the test files finds changed-input, quiet-refresh and late-reply cases on every surface (below) | No simulator or device run of the observer, return, permission or picker flows; classification is a flagged assumption |
| RUN-02 | Plans 10-08 to 10-11 | As RUN-01; missing, partial, unsupported, offline and corrupt inputs have local cases on Home, Forecast and object detail | Weather age policy has no cutoff (explicit bounded uncertainty); classification is a flagged assumption |

### Fresh verification — 2026-11-02

| Check | Result | Evidence and limits |
| --- | --- | --- |
| `flutter test --reporter expanded --timeout 60s` (full suite) | **1205 passed, 12 skipped, 0 failed**, exit 0 | Run at `b393a1d` with no Flutter source change in this plan. Native and device skips remain. It is the same count as 10-11, because this plan changes no app code |
| `flutter analyze lib test` | **1336 findings: 1300 info, 36 warning, 0 error**, exit 1 | Not a clean-analysis claim |
| The same analysis at the migration baseline `89bc56f` | 1354 findings: 1315 info, 39 warning, 0 error | A clean export of `lib` and `test` with the current `pubspec.lock` |
| Introduced versus baseline | 66 findings have no counterpart at the baseline, matched by file, rule and message: 62 infos in tests and 4 infos in `lib` (`no_default_cases` in `object_detail_screen.dart`; `cascade_invocations` and `prefer_constructors_over_static_methods` in `weather_provider.dart`; `prefer_if_elements_to_conditional_expressions` in `celestial_detail_sheet.dart`). **No introduced warning or error.** 84 baseline findings are gone, 3 of them warnings | Line numbers were ignored, so a moved finding is not counted. The one warning in a file this phase touched (`_ref` unused in `ObjectDetailNotifier`) is pre-existing |
| `flutter analyze` with no path | 3534 issues, including errors | Not used as a gate. It analyses `archive/` and the quoted copies under `website/content/source`, whose relative imports cannot resolve outside `lib`. The same copies are checked byte for byte by the site's check |
| Website, index export, commit `68fdc79` | tsc, lint, build (webpack), build:turbo, check and check --http prod all exit 0 | Narrow export of the staged index, own server, `node_modules` and `.next` removed afterwards. A first run failed the webpack build on a misplaced table hunk in `nav-bar.mdx` (`Expected a closing tag for <int>`); the staged blob was rebuilt and the run repeated before the commit |
| Website, index export, commit `807aadd` | the same six, all exit 0 | As above |
| Website, index export, follow-up commit `9aa5fc3` | the same six, all exit 0 | As above |
| Website, copy of the working tree including the owner's uncommitted pages, React sources and my in-place page corrections | tsc, lint, build (webpack), build:turbo, check and check --http prod all exit 0 | Owned server on port 3219 for captures; the check's own server for the HTTP step. A first attempt failed `check` only because my copy script tracked the gitignored Satoshi fonts in its throwaway repository (`Satoshi font files are tracked by git`); the script was fixed and the whole sequence rerun. This is not a repository finding |
| `node scripts/sync-source.mjs --check` | 87 copies match, 0 originals missing | No manifest entry was added or removed by this plan |
| `git diff --check` | exit 0, no output | Checks the uncommitted edits, including the owner's, not committed-code acceptance. The staged set was checked with `git diff --cached --check` before each commit |

### Documentation pass: method

Every page in the plan's list was read against its React source, its canonical Flutter class and the app code that uses it. Four mechanical audits ran first, then the pages were read for what a script cannot see.

1. **Identifier audit.** Every identifier in the React, Flutter, CSS-token and "App uses today" cells of every `DocTable` on the component pages must exist in the code that column names. Result: one hit (`onContextMenu` on the Pressable page), which is a native DOM event and is described honestly as such.
2. **Completeness audit.** Every public React prop and every Flutter constructor parameter of a documented component must appear on its page. It found the gaps corrected below. Remaining hits are optional parameters of pages outside the plan's list (see "Observations").
3. **Usage audit.** Each "App uses today" claim was checked by counting the files in `lib/` (outside `lib/core/design/`) that use the class.
4. **Registration audit.** All 33 component pages have exactly one overview row, one navigation entry, one route and one entry in the check's page list.

The generated React and Flutter snippets in the playgrounds were compared by hand with the real constructors for screen, list row, choice group, readout, status, sheet, dialog, toast and the graph helpers; no mismatch was found. Nothing was run in a browser for this: the playground controls themselves are **not** verified here.

### Corrections made

| Page | Finding | Correction | Committed |
| --- | --- | --- | --- |
| Icon tile | The API said the glyph is drawn at 44% of the tile. CSS and Flutter both draw it at the tile edge times the golden minor (38%: 13, 21 or 34). `onClick`/`onPressed` and Flutter's `round` were undocumented | Glyph size and `round` corrected and added, committed. The `onClick` row documents the owner's uncommitted `AppIconTile.onClick`, which HEAD's React lacks, so it is **not committed** (it was committed in `68fdc79` and removed again in the follow-up below) | `68fdc79`, follow-up |
| Button, Toggle | `onClick`/`onPressed` undocumented; the toggle row said the label is drawn beside the switch, which only the web does | Added; the Flutter behaviour stated | `68fdc79` |
| Nav bar | `AstrNavBar` tabs, `onSelect`, `actionLabel`, `onAction` and every `AstrTopBar` parameter were undocumented | Added | `68fdc79` |
| Text field | The error border was described as red | Named as oxygen airglow, with the message carrying the meaning | `68fdc79` |
| Text field | "Used by add/edit location and search" | Reworded to the add and edit location screen; the Objects screen has no text field. The edit sits inside the owner's modified DocNote line, so it is **not committed** | no |
| Pressable | The React `tone` prop was undocumented | Added | no (untracked owner page) |
| Graph primitives | `NowMarker` and `GraphPill` props, `paintPill` and `paintNowMarker` parameters undocumented | Added | no (untracked owner page) |
| Graph chrome | The tooltip `style` prop undocumented | Added | no (untracked owner page) |
| Graph legend | `AstrLegend.colorOf` takes `objectTone` by name | Corrected | no (untracked owner page) |
| Spinner | The star's adoption was described as pending; `AstrStartup` is drawn by the startup route and by `BootstrapHost`. The location sheet was named as a direct user | Updated to the actual users | `807aadd` |
| Graphs | See next paragraph | Corrected | `807aadd` |

**Graphs page.** It was the stalest page. It listed the altitude graph and the cloud cover graph painter as "mock and unused" and described colours by the first-pass palette (faint white, indigo, blue, orange, light green, amber). Those widgets, the darkness card, the zone bar and the first-pass moon card were deleted in the migration. It now records them as removed, names every layer by design-system tone and stop (checked against `AstrGraphColors`), says the readout meters are drawn in the accent and do not change colour with the score, and describes rise and set, the hourly rows and the cloud bar as the observed place's and the selected hour's. The label sets describe the current visibility card and darkness readout. The prime-view, highlights and darkness constants were re-checked against `prime_view_calculator.dart`, `highlights_logic.dart` and `darkness_calculator.dart` and agree with the prose. **A live defect was fixed:** the page's second example used `tone="amber"`, which is not a tone, so the curve's colour resolved to `var(--color-undefined)`. It now uses `sodium-airglow`. The page's heights bullet (233, 178, 34) is the owner's edit and agrees with `AstrGraph`.

*2026-12-28 (Phase 19 plan 19-16):* the Tonight's highlights stack named above (`highlights_logic.dart`, the provider, the entity and `HighlightsFeed`) was removed after Home moved to Events of today; this record is kept as written.

### Page-by-page disposition

"Owner" means the page is an uncommitted owner edit or an untracked owner page. All dispositions are from reading the page against source and the audits above, not from a browser.

| File | State | Disposition |
| --- | --- | --- |
| `website/content/components.mdx` | owner edit | Reviewed. Every one of the 33 pages has exactly one row, and the new rows resolve. No change |
| `website/content/graphs.mdx` | owner edit (heights) | Corrected, mine committed (`807aadd`) |
| `components/button.mdx` | tracked | Corrected (`68fdc79`) |
| `components/choice-group.mdx` | owner, untracked | Reviewed, matches `AstrChoice`, `AstrChoiceGroup` and `AppChoiceGroup`. Used by the catalogue and add-location screens |
| `components/focus-and-hit-targets.mdx` | owner, untracked | Reviewed. The claim that the top bar's drawn 34 controls lack a 55 hit area is true of `AstrTopBar` today |
| `components/graph-chrome.mdx` | owner, untracked | Corrected, uncommitted. Head, plot, axis and tooltip tokens verified against CSS and Dart |
| `components/graph-legend.mdx` | owner, untracked | Corrected, uncommitted |
| `components/graph-primitives.mdx` | owner, untracked | Corrected, uncommitted. The 2 s pulse and the 233, 178 and 34 steps verified |
| `components/icon-tile.mdx` | owner edit | Corrected, mine committed (`68fdc79`) |
| `components/list-row.mdx` | owner, untracked | Reviewed, matches `AppListRow` and `AstrListRow`; eight app files use it |
| `components/nav-bar.mdx` | owner edit | Corrected, mine committed (`68fdc79`). The owner's `NightPickerSheet` excerpt and DocNote verified |
| `components/pill.mdx` | owner, untracked | Reviewed. Usage claims verified |
| `components/pressable.mdx` | owner, untracked | Corrected, uncommitted |
| `components/rating-bars.mdx` | owner, untracked | Reviewed. See Observations for the visibility card |
| `components/readout.mdx` | owner, untracked | Reviewed; the paragraph added by plan 10-11 is current |
| `components/screen.mdx` | owner, untracked | Reviewed against 10-06 and 10-07. Current |
| `components/sheet.mdx` | owner, untracked | Reviewed. Golden shares, snap sizes, handle and padding verified in `AstrSheet` |
| `components/spinner.mdx` | tracked | Corrected (`807aadd`) |
| `components/status.mdx` | tracked | Reviewed. Current with the busy-action contract |
| `components/text-field.mdx` | owner edit | Corrected; the error-border row committed (`68fdc79`), the usage note is not |
| `components/theme.mdx` | owner, untracked | Reviewed. `AstrTheme` is used by `MyApp` and `BootstrapHost` |
| `components/toggle.mdx` | owner edit | Corrected, mine committed (`68fdc79`). Owner token column verified against `AstrGlassToggle` |
| `website/content/source/manifest.json` | owner edit | Unchanged by this plan. 87 entries, no original missing, every copy present. The owner's removal of eight legacy entries and addition of `night_picker_sheet.dart` are intact; the nine deleted copies and the new copy remain uncommitted owner work |
| Other owner pages (not in the plan's list) | owner edits | `cloud-cover-graph`, `conditions-graph`, `object-graph`, `sky-state`, `visibility-card` (tracked) and `hourly-forecast` (untracked) passed the identifier audit with no finding; their colour, size and token claims match `AstrGraphColors`, `AstrGraph` and `AstrVisibilityCard`. Not edited |

### Page captures

Headless Chrome, 1440 and 500 pixels wide, from the working-tree build served on an owned port, for `/graphs`, `/components/icon-tile`, `/components/nav-bar`, `/components/spinner`, `/components/pressable` and `/components/graph-primitives` (12 captures in the scratch directory; they disappear on restart). Only `/graphs` at 1440 was looked at: the page renders, the conditions graph shows its five layers with the legend names and the tables read correctly. The capture ends at the Object visibility heading, so the corrected altitude example (`sodium-airglow`) was **not** seen. The other eleven captures were taken and **not reviewed**. No 200% text, Red Mode, reduced-motion, keyboard-focus or control-state review was done.

### Runtime documents

`docs/runtime-contracts.md`, `docs/session-handoff.md` and `docs/next-steps.md` now open with the actual implemented Phase 10 behaviour and the remaining gates, and label their older checkpoints as historical. Section 11's phase order is unchanged. `docs/next-steps.md` carries an owner edit in sections 2, 5 and 6; only this plan's hunks are committed.

### Cross-surface evidence review

A name search of the test files (a heuristic: it shows a case exists, not that its assertions are sufficient). The full suite passing is the evidence; this table shows where the scenarios live.

| Surface | Test cases | Changed input | Quiet refresh | Partial or unsupported | Error | Recovery or Retry | Late reply |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Home (12 files) | 92 | 10 | 13 | 19 | 19 | 15 | 10 |
| Forecast (2 files) | 20 | 5 | 7 | 6 | 3 | 3 | 2 |
| Object detail (5 files) | 82 | 8 | 9 | 10 | 23 | 19 | 3 |
| GPS and startup (11 files) | 118 | 10 | 15 | 9 | 28 | 39 | 6 |

The files are the ones named in the 10-02 to 10-11 summaries. A keyword can match more than one column, so the columns do not add up. Forecast has the thinnest error and late-reply coverage by name (3 and 2); the 10-10 summary describes its race tests by key rather than by those words.

### Commit audit

90 commits lie between `89bc56f` and `b393a1d`: 55 app commits (with the runtime contract where it changed), 26 website-only commits and 8 docs-only commits. One commit mixes scopes: `1072712` (10-04) staged `docs/runtime-contracts.md` with five website files. No commit stages anything under `.planning/` or the root `CLAUDE.md`. The two website commits of this plan touch only `website/`.

### Owner edits left uncommitted

The untracked owner pages named above, including the corrections made in place to four of them (pressable, graph-primitives, graph-chrome, graph-legend); the owner hunks of `components.mdx`, `graphs.mdx`, `icon-tile.mdx`, `nav-bar.mdx`, `text-field.mdx`, `toggle.mdx`, `manifest.json`, `next-steps.md` and the other owner-edited pages; the nine deleted source copies and the new `night_picker_sheet.dart` copy. No decision to commit these is recorded in `10-CONTEXT.md`, so they are the owner's to commit.

### Observations (not fixed; outside the plan's files or outside docs)

- `bortleProvider` returns a hard-coded class 4 with a TODO, and nothing reads it; tests override it. Recorded on the Graphs page.
- The visibility card draws zero lit rating bars beside the quiet "No data" pill when the zone is unknown. The words carry the meaning, but the Rating bars page says zero bars must not imply a poor sky.
- Optional parameters not on their pages: `AstrTimeCell.label` (conditions card), `AstrMoonCard.assetDirectory`, `AstrBusyAction.onPressed` (sky hero), `AppConditionsGraph.cloudData`, `AppCardPair.children`.
- Several pages report "same, through AstrNavBar" in the app column. It is accurate but says little.

### Not run in this plan

- Any simulator or physical-device run; live Red Mode, 200% text and reduced-motion review; the human checks of plans 10-01 to 10-11 (`.planning/WINDOWS.md`, entries 1 to 6, all still open).
- Driving the playground controls, keyboard focus and generated-example copy in a browser.
- A scientific or release qualification. Weather age-only usability remains an explicit bounded uncertainty.
- Phase 11 typed events and heights, catalogue sources and breadth, the nightly Forecast model, and Phase 20 device qualification. Phase order is unchanged.

### Hand-off to verify-work (D-23)

Verify-work applies in-scope design improvements directly in its own session, with the matching docs, code and change-specific checks, and without a separate fix-planning or re-verification cycle. It should assess the two descriptor-less prohibitions (no pressure to enable location or to accept reminders; no claim of scientific certainty, current location or confirmed catalogue miss) and the three flagged classification rows (DOC-03, RUN-01, RUN-02) explicitly. They are not closed here.
