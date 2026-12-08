# Hand-off for the owner: quick task 261108-kji (adopt the Time rules across the whole design system)

Written by plan 24 from recorded output (git log, the gates, the guards, the helper). Branch `feat/reliability-foundation`, HEAD `217e61b`, task range `a8875bd..HEAD`: 47 commits (11 app, 36 website, none mixed). Nothing is pushed, nothing was deployed, no Cloudflare Worker or production call was made. Plain facts; proposals are marked.

Not committed and never touched by this task: `docs/catalogue-spec.md`, `docs/next-steps.md`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/build/`, `.gitignore`, and `.planning/` (PROJECT, REQUIREMENTS, ROADMAP, STATE, and the rest). They are the owner's own working-tree changes.

## 1. Commits, grouped by plan

App commits (`lib/`, `test/`, `website/content/flutter/` mirror, never website pages) and website commits are separate. The list is the output of `git log --reverse a8875bd..HEAD`.

| Plan | Hash | Kind | Subject |
| --- | --- | --- | --- |
| 06 | c5bcc48 | website | shared docs components and shell styles from the layout audit, tables reflow on a narrow article |
| 06 | fd9a572 | website | docs shell framing and spacing match the older component pages |
| 07 | 13b85b2 | website | Time page tables, plots and demos fit a narrow article |
| 07 | 671da84 | website | app preview frames match the older component pages |
| 08 | 34ae6a4 | website | button and icon tile motion on the Time ladder and orbit curves |
| 08 | 1cdda21 | website | interactive component motion on the Time ladder |
| 09 | df5a44f | website | indicator and graph motion on the Time ladder |
| 09 | dc5997a | website | docs shell transitions on the Time ladder |
| 10 | 938866a | website | AppSpinner logo shape: the mark rises, settles and turns |
| owner-approved | 1993426 | website | repair AppSkyState and AppStartup in app-widgets (HEAD did not parse); 1 file |
| owner-approved | bc9a0c2 | website | the owner's whole website work in progress, 69 files (see section 2) |
| 11 | c6f562f | website | AppStartup is the Time ladder proposal: logo, ring, wordmark, Moffat glow, no loader |
| 11 | 4cba33d | website | wrapper and override CSS deleted, Time example rebuilt from the components |
| 12 | 6deff79 | website | Spinner page documents the logo loader with a live preview |
| 12 | b558399 | website | Screen page documents the ladder startup and the hand-off over the dimmed Home |
| 12 | 0aba69f | website | Time page startup section describes the components |
| 13 | 7102a92 | website | DocTiming component and the Button Timing section |
| 13 | c7f362e | website | Timing sections for the icon tile and the toggle |
| 13 | f80d0bd | website | Timing sections for the primitives and the Layout and data pages |
| 14 | 3720e6c | website | Timing sections for Status, Toast, Dialog, Cloud bar, Sky hero |
| 14 | b57e1b2 | website | Timing sections for Spinner, Text field, Nav bar |
| 14 | 7f509be | website | Timing sections for Sheet, Pill, Rating bars |
| 15 | d873958 | website | Timing sections for Moon card, Conditions card, Highlights |
| 15 | d72dfa9 | website | Timing sections for visibility card, sky state, three graphs |
| 15 | 241304e | website | Timing sections for graph primitives, legend, chrome |
| 16 | 303b40a | app | AstrTime and the orbit-out curve, mirrored from the website |
| 16 | bda095a | website | the check compares the Dart time tokens with scale.css and the derivation data |
| 16 | 5222db8 | app | AstrCurves orbit in, orbit in-out, the two springs and linear |
| 16 | ec572bd | website | the check compares the Dart curves and springs with the CSS tokens |
| 17 | 2914c25 | app | glass components animate on the Time ladder and orbit curves |
| 17 | a4b3672 | app | list row and nav bar animate on the Time ladder and orbit curves |
| 17 | 62cf6f1 | website | Toggle, Nav bar and Pressable pages state the Flutter timing |
| 18 | 077995b | app | toast entrance animates on the Time ladder |
| 18 | 0d2ad3b | app | graph pulse, cloud bar fill and spinner turn on the Time ladder |
| 18 | 263ac3d | website | Toast, Cloud bar, Spinner and graph pages state the Flutter timing |
| 19 | 9b1ed59 | app | AstrCloudBar compact, the mirror of the web compact cloud bar |
| 19 | 9fb83fa | app | AstrCloudBar compact edge-case tests |
| 19 | 4c71a08 | website | Cloud bar page documents the Flutter compact mirror |
| 20 | 9d8b45d | app | AstrSpinner logo shape (also the transparent mark `assets/icons/astr/astr-mark.png`) |
| 20 | 442c730 | website | Spinner page documents the Flutter logo shape |
| 21 | 66fa243 | app | AstrStartup is the ladder sequence; `onLeaving` and `AstrStartupHandoff`; app callers pass the transparent mark |
| 21 | 8dce6ef | website | Screen, Spinner and Time pages state the Flutter startup, hand-off and logo-only spinner |
| 22b | 9d4505b | app | sheet and dialog open over f55 with the orbit curves; toggle thumb colour takes f21 |
| 22b | 5349664 | website | Sheet, Dialog and Toggle pages state the Flutter f55 modal style |
| 23 | 14d7824 | website | pages describe the finished Time work |
| 23 | 78d617b | website | Sheet and Text field pages corrected (two false statements found) |
| 23 | 217e61b | website | `check-docs.mjs` enforces the Time rules and a Timing section on every component page |

Plan 22 (parity scan) and plan 24 (this one) committed nothing.

## 2. The two owner-approved commits (the owner's work in progress)

The owner approved committing their whole `website/` work in progress so that the branch builds. There are therefore no owner-dirty and no untracked website files any more, no OWNER-LINE row and no held edit (`python3 $H owner-line-report` prints "no owner-line or held records"), and no page is "edited in the working tree only". The lists the plan asks for ("untracked owner pages edited in the working tree", the per-class guard report) are empty or collapse to one class (everything committed).

- `1993426` (1 file): `website/src/components/app/app-widgets.tsx`, 19 insertions, 23 deletions. HEAD had 8 syntax errors in the `AppSkyState` and `AppStartup` region; the commit holds the owner's repair and the use of the shared spinner, pill and rating components.
- `bc9a0c2` (69 files, 1428 insertions, 1426 deletions): 
  - 25 pages under `website/content/`: `components.mdx`, `graphs.mdx` and 23 `components/*.mdx`, of which 14 were untracked (choice-group, focus-and-hit-targets, graph-chrome, graph-legend, graph-primitives, hourly-forecast, list-row, pill, pressable, rating-bars, readout, screen, sheet, theme).
  - 18 route files `website/src/app/components/*/page.tsx` (choice-group, dialog, focus-and-hit-targets, graph-chrome, graph-legend, graph-primitives, hourly-forecast, list-row, pill, pressable, rating-bars, readout, screen, sheet, spinner, status, theme, toast).
  - Components and tokens: `component-playgrounds.tsx` (new, 228 lines), `app-graph-chrome.tsx` (new), `app-foundations.tsx`, `app-feedback.tsx`, `app-graphs.tsx`, `app-icons.tsx`, `app-object-graph.tsx`, `graph-pill.tsx`, `playground.tsx`, `tokens.ts`, `app-ui.css` (156 lines changed, including the plan-08 pressable token edits), `src/app/styles.css`, `src/lib/docs-nav.ts` (+33), `src/mdx-components.tsx` (+2).
  - `website/scripts/check-docs.mjs` (4 lines), `website/content/source/manifest.json`, the new `website/content/source/lib/app/router/night_picker_sheet.dart`, and 9 deleted source copies (section 4).
  - Commit message states it includes the plan-08 token edits to the pressable rules.

Audit that no other commit carried an owner hunk: the ten commits before `bc9a0c2` were intersected with the files of the two owner commits. Only `671da84, 34ae6a4, 1cdda21, df5a44f` (all `app-ui.css`) and `938866a` (`app-ui.css`, `app-foundations.tsx`) touch such a file. Every added line of each of those five commits is present in the new text of the helper's edit record (t72, t81, t82, t91, t101): 0 lines outside the record. The helper's own `audit` command could not be used for them (it needs a `committed` record, which was not written for t72 to t101; its recorded states predate the owner commit). Every later commit touched files that were already tracked and clean.

## 3. Layout (D-03), what was off

Full text in `layout/layout-report.md`; the commits are c5bcc48, fd9a572, 13b85b2, 671da84. Fixed once in the shared components and CSS: tables scrolled sideways at 500 px (10 of 17 on the component pages, 5 of 9 on Time; now 0), code lines cut off (they wrap now), identifiers split inside cells (a token is one code piece), viewport units and rem as sizes in the docs chrome, captions wider than the measure, KaTeX at 19.36 px, `.app-stage` padding eating the width at 500 (378 of 448 px, now 420), playground rows collapsing at 608 px (now under the 377 breakpoint). Time page: the ladder and ease tables, two equations, plot scale (viewBox 377), keys, duration lanes.

Final measurements on this tree (`layout/final2-*.png`, `layout/final2-shots.txt`, read from the owner's dev server): no horizontal page overflow on Spinner, Screen or Cloud bar at 1280 or 500, no table or code block scrolling sideways on those three pages. Page heights now: Screen 19184 px at 1280 and 26719 at 500, Time 18920 at 1280 and 26607 at 500, Spinner 5709 / 7840, Cloud bar 7448 / 10169, List row 4029 / 5272, Choice group 3204 / 4077, Readout 4009 / 5185, Hourly forecast 3591 / 4391. (The layout report had Screen at about 18.4k at 500 and Time at 17.5k at 1280: the Timing sections and the startup and adoption text added since made them taller. The lead said Screen is about 17.5k; measured is 19184 at 1280.)

## 4. Deletions across `a8875bd..HEAD` (listed, all intended)

`git diff --diff-filter=D` lists 10 files:
- `website/src/components/app/app-startup-timeline.tsx` (4cba33d: the wrapper deleted by D-01; its `.app-startup-timeline*` rules were removed from `app-ui.css` in the same commit, and the `star` shape and its CSS and tests by A-15, which were line removals, not file deletions).
- 9 stale source copies under `website/content/source/lib/` (in bc9a0c2, the owner's commit, with the manifest change): `core/widgets/glass_panel.dart`, `features/dashboard/presentation/theme/graph_theme.dart`, and `features/dashboard/presentation/widgets/{altitude_graph,bortle_bar,cloud_bar,cloud_cover_graph_painter,darkness_card,graph_legend_item,moon_phase_card}.dart`.
No deletion in any app commit.

## 5. Motion map (D-02)

31 rows (M-001 to M-031), all applied: `motion/parity.md` reads 31 OK, 0 DIFFERENT (M-005 thumb colour and M-012 sheet and dialog were DIFFERENT after plan 22 and were closed by 9d4505b). Owner decisions in `motion/motion-map-decisions.md`: A-01 to A-14, A-16, A-17 accepted as recommended, A-15 amended (the star spinner is not kept: the logo shape replaces every use, the `star` shape is removed from web, Flutter, docs and tests), A-00 the line-class policy by default. No row is deferred. A-17 (edit the 14 untracked pages in the working tree only) became moot: they were committed with the owner's approval and carry their Timing sections in plan 13 to 15 commits. Every one of the 33 component pages has a Timing section with a `DocTiming`.

## 6. Open decisions for the owner

1. **Screen page structure (L-01, L-02).** The Screen page is 19184 px tall at 1280 (the lead's figure was about 17.5k; the page grew with the Timing and startup text), with two playgrounds (three React and Flutter tab strips), a loose Dart excerpt under the Implementation tabs, and the whole startup specification. I asked whether the startup specification should move onto its own page; the owner has not answered. Options in `layout/layout-audit.md`: (a) one page with the startup as its own section and outline entry, (b) a separate startup page (recommended there), (c) leave it. Nothing was changed.
2. **Layout rows marked `owner`.** L-03 (Preview and the first playground frame are the same markup on List row, Choice group, Readout, Hourly forecast, Pill: keep, show a set, or drop the Preview), L-05 (no lead line under Variants, Implementation and Design tokens on those pages; prose is the owner's), L-06 (app facts are long body paragraphs, not `DocNote`; which to wrap), L-14 (a card in the ink stage is a box in a box: keep the stage, drop it for cards, or drop the duplicate Preview), L-16 (`--measure: 76ch` gives first lines of 84 to 96 characters; `scale.css` is the owner's file), L-61 (split the Time page, now 18920 px at 1280), L-62 (the startup and adoption sections are about 30 percent of the Time page; recommend linking to Spinner and Screen), L-63 (the Time example's Home mock: plan 11 rebuilt the example from the components and deleted the wrapper, so this is likely resolved; not re-judged here).
3. **L-09, inline code in prose.** Tables turn identifiers into code through `DocTable`, but inline code in running prose needs one `code` mapping in `website/src/mdx-components.tsx`. The file is now committed; the edit was not made.
4. **Retry icon tile has no 55 hit area (Flutter and web).** In the compact cloud bar the Retry control is a small icon tile (Flutter `AstrTileSize.sm`, web the compact tile); the text Retry of the regular bar has a 55 hit area (`.app-cloudbar-retry::after`, `min-width` and `min-height` f55), the tile does not. `website/AGENTS.md` says a control drawn under 55 must still have a 55 hit area in the app. Not fixed in this task.
5. **Sheet slide and snap curves stay the framework's.** Flutter 3.35.1 reads only `duration` and `reverseDuration` from `sheetAnimationStyle`, so the sheet takes the f55 step but its slide and scrim are drawn on the framework's curves; `DraggableScrollableSheet(snap: true)` has no snap duration at all, so the snap between shares is not on the ladder. The dialog fade does take the orbit curves. The Sheet and Time pages say so. Drawing the sheet on the orbit curves needs a custom route (proposal, not done).
6. **Two stale comments (comments only, not changed):** `website/src/components/app/tokens.ts:62` ("There is no Dart mirror yet, by design") and the comment above `timeChecks()` in `website/scripts/check-docs.mjs` (line 177 to 178, "no Dart comparison"). Both are contradicted by `astr_time.dart` and `timeDartChecks()`. Plan 23 added a comment beside its own addition (check-docs.mjs:327) that names the supersession.
7. **Two stale comments in the app:** `/// The actual app icon, as the launcher uses it.` on `logo` in `lib/app/bootstrap.dart:155` and `lib/features/splash/presentation/splash_screen.dart:35` (the logo is the transparent mark now), and `splash_screen.dart:10` ("replaces the star with the shared error status": the star shape is gone).
8. **The screens' work** (`motion/screens-outside-scope.md`, all outside the design components and not done):
   - The router's Home transition is still a plain 300 ms `FadeTransition` with no curve (`lib/app/router/app_router.dart:98-104`); the proposal is `AstrTime.f55` on `AstrCurves.orbitInOut`, or `AstrStartupHandoff`. `startup_routing_test.dart` pins the 300 ms.
   - Nothing composes `AstrStartupHandoff`, so the startup route fades into Home with no dimmed Home and no logo loader between them, and `onLeaving` has no caller outside the hand-off.
   - Nothing chooses `AstrSpinnerShape.logo` (the one direct spinner, `forecast_screen.dart:211`, and every indirect loader draw the ring).
   - `AstrConditionsCard` never passes `compact` to `AstrCloudBar`, so no screen shows the compact form.
   - Two dead page-transition extensions (`slide_extension.dart`, `fade_extension.dart`), which share the name `GoRouteExtension`.
   - The app callers already pass the transparent mark `assets/icons/astr/astr-mark.png`, so the startup no longer shows a square: this changed from the earlier statement that callers passed the old icon. No caller in `lib/` passes `assets/favicon/Icon.png` any more; only the launcher-icon configuration in `pubspec.yaml` (lines 182, 186, 189) still names that file.

## 7. Design choices made under D-01 and D-02 that the owner may change

- The logo spinner has no `scrim` prop (A-16): the scrim, the Dialog `--fill` over the dimmed Home, belongs to the hand-off (web `StartupHandoff`, Flutter `AstrStartupHandoff`). Both startups have an `onLeaving` callback that starts the hand-off when the exit begins; `AstrStartupHandoff` has no caller yet.
- The `star` spinner shape is retired on both platforms (A-15 amended); no consumer remains.
- The compact Retry tile glyph is the one chosen in plan 19 (Flutter) and in the web compact cloud bar (a8875bd); not re-checked here.
- The table reflow rule on narrow articles: rows stack as label and value pairs under the 610 container (`DocTable`, the Time ladder and Ease tables use the same hook).
- New component `DocTiming` (7102a92) renders the Timing section of every page; the Dart column is generated from the step and curve named in the page.
- Docs chrome was brought onto the ladder (A-11, A-12, plan 09, commit dc5997a: 200, 240, 400 and 700 ms and `--docs-ease` removed, explicit reduced-motion guards instead of a catch-all).
- `AstrCurves.spring` and `springSoft` are valid only at `AstrTime.f89`; the Flutter toggle thumb colour is f21 on orbit-out.
- Marked exceptions that stay (listed by the guards): 7 in `app-ui.css` (the startup and loader cycle arithmetic), 2 in `docs.css` (demo variables), 2 TSX copy-confirmation timers (A-13), 4 Dart toast reading times. One note from the guard: the marker at `app-ui.css:146` is reported as unused.

## 8. `check-docs.mjs` additions that need the owner's review

All additions only, none removing an earlier line. Line numbers at HEAD:
- `timeDartChecks()` (lines 235 to 289, plans 16, commits bda095a and ec572bd): compares `AstrTime`, every `AstrCurves` curve and every spring sample with `scale.css` and `time-fit.json`.
- `motionTokenChecks()` (671) and its scanner (the block from line 325 to 710; plan 23, commit 217e61b, 388 lines): a JS port of the guard script. Fails a free duration, delay or curve in `app-ui.css`, `docs.css`, the 50 TSX files and the 15 Dart files other than `astr_time.dart`; a `motion-allow: <reason>` comment is the exception (15 in use, all printed); a marker without a reason fails.
- `timingPageChecks()` (691 to 710): each of the 33 pages needs `timing` in its section list and a `DocSection id="timing"` holding a `DocTiming`.
- The earlier additions from task fvd, already committed before this task: `timeChecks()` (179), `timePortChecks()` (290), `timePageChecks()` (309).
- The negative tests of plan 23 were run in the gate's scratch copy only (a time literal, a bezier, `Curves.`, `Duration(milliseconds:)`, an inline transition, a `setTimeout`, a removed Timing section: each fails with the file and line).

## 9. Row for `website/AGENTS.md` (proposal, not edited)

`website/AGENTS.md` has no row for the motion tokens, and the file is the owner's: its source-of-truth table (lines 40 to 50) could gain one row: "Time steps and curves | `src/app/scale.css` (`--time-f*`, `--ease-*`), `src/components/app/tokens.ts` (`TIME`), `content/flutter/astr_time.dart` (`AstrTime`, `AstrCurves`) | components, docs chrome, Flutter". The check already enforces it.

## 10. New tools and helper state (planning only, never committed)

In the task dir: `261108-kji-guards.py` (guard commands), `261108-kji-stage-mine.py` (staging helper), `261108-kji-verify-website.sh` and `261108-kji-verify-flutter.sh` (the gates), `261108-kji-post.sh`, `261108-kji-watch.sh`, `261108-kji-cdp.cjs` (read-only Chrome over localhost). Helper state is stale after the owner commit: its owner snapshots and edit records (t72 to t101) predate `bc9a0c2`, the `committed` records exist for t111 to t143 only, `created` lists `website/src/components/docs/demos/startup-handoff.tsx` (committed in 4cba33d, tracked), and `wip saved: t211, t212, t213` refers to work plan 21 committed. `owner-check` passes: index empty, no owner file changed, Flutter tree clean. Nothing here needs action.

## 11. Disk and processes

Free disk after all runs: about 11 GiB (12 GiB before). The website gate's scratch folder `$TMPDIR/astr-kji-gate` holds 478 MB (the `node_modules` clone, kept so the next gate run is fast; the scratch build output was deleted by the gate, about 106 MiB freed). The Flutter gate removed its own build artifacts. The owner's APKs under `build/app/outputs` and `website/.next` were not touched. The owner's dev server (pid 11835, port 3001) listens as before; port 3107 is free. Disk is at 98 percent, so the website gate floor (8 GiB) is close.

## 12. What was NOT run

- The app was not launched on a device or simulator; no screen, route or hand-off was run. Flutter behaviour is proved by the widget tests and the analyzer only.
- No `flutter build`, no iOS or Android build, no integration test.
- The Time page startup example was not captured as screenshots at 1.2 s and 2.6 s: the capture tool takes whole-page slices after load, so the frame cannot be pinned. A timed probe of the page stands in (`layout/final2-time-startup-probe.json`): the startup element is present and ready at about 1.2 s and is gone with the logo spinner (`app-spinner is-logo`) shown at 1.9 s, 2.6 s and 3.2 s, measured from the probe start, not from page load. The still images of the Time, Spinner, Screen, Cloud bar and the five Layout and data pages at 1280 and 500 are `layout/final2-<page>-<width>-N.png`.
- No browser test with reduced motion switched on for the final tree.
- Nothing was pushed or deployed; no production or Worker call.

## 13. Gate results

| Gate | Result |
| --- | --- |
| Website (scratch copy, `baseline/gate-final.txt`) | all 10 steps ran: tsc, lint, guarded sync (copies already match), sync --check, static check (includes the time family, time port, time dart, time.mdx, motion token and timing page checks: 15 marked exceptions, 33 pages), webpack build, turbopack build, `check --http prod` on port 3107, dev server untouched. 0 NOT RUN. `RESULT: all website gates passed` |
| Flutter, first run (`baseline/flutter-final-run1-flaky.txt`) | analyzer 1355 findings (baseline 1355), tests 1451 run, 1450 passed, 12 skipped, 1 failing: `input_recovery_provider_test.dart` "leaving the foreground stops recovery; a resume tries once at once". This run overlapped with a screenshot session using the same machine. The test file passed 3 of 3 times alone and the suite passed in full on the rerun. It is a timing test from quick task 261107-vnt, not touched by this task (the only `lib/features` and `lib/app` change in the task range is a two-line default-logo edit in `splash_screen.dart` and `bootstrap.dart`, plan 21). Reported as a flaky failure under load; not fixed |
| Flutter, rerun with nothing else running (`baseline/flutter-final.txt`) | analyzer 1355 findings (baseline 1355, all in the baseline), tests 1451 run, 1451 passed, 12 skipped, 0 failing. `RESULT: flutter gates passed` |
| css-braces | `app-ui.css`, `docs.css`: ok |
| css-motion, working tree and `--head` | `app-ui.css`: 0 findings, 7 marked exceptions; `docs.css`: 0 findings, 2 marked exceptions; `styles.css`: 0. HEAD-LINE 0, OWNER-LINE 0 (one class: everything is committed) |
| tsx-motion | all `components/app` and `components/docs` TSX: ok, 2 marked exceptions |
| dart-motion | `website/content/flutter` and `lib/core/design`: ok, 4 marked exceptions each (the toast reading time) |
| page-timing | 33 of 33 pages ok |
| Mirror | all 16 `website/content/flutter/astr_*.dart` identical to `lib/core/design/` by `cmp` |
| Stale-statement sweep | re-run (`baseline/stale-sweep-final.txt`): every hit is one plan 23 recorded as KEPT (history columns of the Time page adoption table, the 300 ms router fade, the text field's decision, `app-spin` keyframe name, offline.mdx 300 ms pause, the star sentence); nothing new. The two comments in section 6 items 6 and 7 are still there |
| Audits | owner-check ok; index empty; `git status -- lib test website/content/flutter` empty; the one recorded untracked file (`android/build/reports/problems/problems-report.html`) matches its sha256; no commit mixes website and app paths (including both owner commits, which are website only) |
