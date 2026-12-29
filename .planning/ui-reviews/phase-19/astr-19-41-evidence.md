# Plan 19-41 evidence: the final tree of plans 19-36 to 19-40

Date: 2026-12-29. Every command in section 1 was run on this date, on branch `main`, at commit `eab8c286a8ebf144a7ad4005ac899361110ad3ce` (plan 19-40's close-out), with `git status --short` showing only `.planning/state.json` (orchestrator tracking) before the run. Tools: Flutter 3.35.1 (stable), Dart 3.9.0, Node v25.8.2, npm 11.11.1, macOS 27.2.1. Output is real; where it is trimmed that is said. Raw logs of the runs are in the session scratchpad. No production Astr service was called (no Worker, no `/health`). No device was used; nothing in this file is a device result.

## 1. Commands and real results (Task 1)

### 1.1 `flutter test --no-pub` (the whole suite, one run)

```
02:06 +4656 ~126: All tests passed!
EXIT=0
```

Started 08:17:31Z, ended 08:19:38Z. **4656 passed, 126 skipped, 0 failed**, in one run. The baseline of plan 19-29 was 4555 passed, 121 skipped, 0 failed.

- The three files that failed once at random before (`input_recovery_provider_test`, `iss_objects_route_test`, `sky_path_test`) all passed in this run, so no file had to be re-run alone to separate a failure. The orchestrator reported that `sky_path_test` ("search, preview, move through midnight, aim, restore live time and change site") failed in its wave-2 full run and passed alone twice, and that plan 19-40's executor saw `input_recovery_provider_test` fail in a parallel run and pass alone. **Neither failure reproduced here.** They remain unproven flakes (open finding 3.17): one passing run does not show that the cause is gone, and a failing run was not seen on this tree, so no cause is claimed.
- Skip count, 126 against 121: the un-skipped plus 10 test in `atmospherics_sheet_test.dart` (open finding 19-24-F1) takes one off, and plan 19-40 added three scenes (`narrow`, `narrow-200`, `phone-150`) to the opt-in capture group of `home_screen_states_test.dart`, each plain and under Red Mode, which adds six skipped captures (they skip unless `ASTR_CAPTURE_DIR` is set). 121 - 1 + 6 = 126. Checked: running that file alone reports `+21 ~30` with the skip reason "set ASTR_CAPTURE_DIR to write the screenshots", and the diff of `test/` against `497837bd` adds no other `skip:`. The expected one-lower count was therefore not met, for a reason that is stated and accounted for to the test.
- Passed count, 4656 against 4555: 101 more, from the tests added by plans 19-36 to 19-40 (19 test files changed, 1549 lines added against 144 removed in `git diff 497837bd..HEAD -- test`).

### 1.2 `flutter analyze --no-pub lib`

`573 issues found.`, exit 1. By severity: **0 errors, 22 warnings, 551 infos.** Baseline (plan 19-29): 572 findings, 0 errors, 22 warnings, 550 infos. So the warnings are unchanged (22), and there is one more info.

`git blame` was run on every one of the 573 lines against the commits since `497837bd`. Two findings sit on a line written by a plan 19-36 to 19-40 commit, both on the same line and both infos:

| File | Line | Rule | Commit |
| --- | --- | --- | --- |
| `lib/features/profile/presentation/providers/user_locations_provider.dart` | 36 | `always_specify_types`, `only_throw_errors` | `901969f0` (plan 19-39, the `throw` of the read failure that makes a failed read an error) |

No warning and no error is new. The net count is +1 against the baseline of 572 (two infos are new, so one older info is gone; which one was not identified, because no per-finding list of the baseline exists). They are left as they are (this plan changes no code); recorded as finding 3.25 in section 4.

### 1.3 Mirrors and source sync

- `cmp` of every `website/content/flutter/astr_*.dart` against `lib/core/design/`: 22 identical, 0 different, 0 without an app copy.
- `node website/scripts/sync-source.mjs --check`: `ok   145 source copies match the repository (0 originals not present)`, exit 0.

### 1.4 Website, in the order of `website/AGENTS.md` (each run once, status captured)

| Step | Result |
| --- | --- |
| `npx tsc --noEmit` | exit 0, no output |
| `npm run lint` | exit 0 |
| `npm run build` | exit 0, every route prerendered as static |
| `npm run build:turbo` | exit 0, every route prerendered as static |
| `npm run check` | exit 0; the last lines are `ok` lines (content/data zone accuracy, journey markers, vectors, Dart files confined to content/flutter); no line begins `FAIL` |
| `npm run check -- --http prod` | exit 0: `ok   prod: all pages return 200 with the expected content, icon.png is 200`, `ok   prod: headless Chrome console is clean`, `ok   prod: server log is clean`. This serves the local build on 127.0.0.1 (port 3107, a `next start` that the script started and that ended with it); no production service was called |

Precondition: `pgrep -fl "next dev"` printed one process, pid 70642. Its working directory is `/Users/hp/Desktop/Work/Repositories/tapforce`, a different project; no process used Astr's `website/.next`. It was not touched, and the two builds and the HTTP check were run.

### 1.5 Not run

- The three-port visibility and sky checks (`scripts/astr_sky.py`, the Dart model tests as a port check, the website TypeScript port as a port check): no scorer or model changed in plans 19-36 to 19-40. The whole Flutter suite ran the Dart model tests.
- The three event validators and the Python reference generators: no event finder or reference changed in plans 19-36 to 19-40.
- Whole-repository `flutter analyze` (the plan's command is for `lib`): its 4458 errors under `website/` and `archive/` (plan 19-29, 1.2) are known and not a baseline.
- Any physical-device run.

## 2. The running-app look (Task 2)

### 2.1 How the screens were drawn

Simulator: iPhone 17 Pro, UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share that name; `xcrun simctl list devices` named this one, Booted, before the run). Native simulator captures are 402 wide (1206 x 2622); the simulator cannot be resized to 320. Debug build, `flutter run -d <UDID> -t tmp_19_41/main.dart`, scene switched through a host file.

A temporary entry point `tmp_19_41/main.dart` (outside `lib`, never committed, deleted afterwards) drew the **real** `ForecastScreen`, `HomeScreen`, `AtmosphericsSheet`, `AddLocationScreen`, `ToSScreen`, `LocationsScreen`, `LocationSheet` and `CatalogScreen` over fake sources: a fixed place (Tenerife, 28.3 N 16.5 W, chosen because it is outside the aurora eligibility so no Kp request exists), a fake weather envelope of 624 hours with a made-up cloud value per night, a fake air-quality envelope that ends at 12:00 UTC on day plus 4, a fixed zone 3 and elevation, a fake solar flux, a scripted geocoding source, a settings repository whose write fails, a location repository whose read fails, and offline catalogue services. The real bundled JPL kernel computed every astronomical value, and the real night-keyed chain, the real retained-window function (`weatherWindow`) and the real air-quality rule decided what each screen says. The fake stood in for the cache (`CachedWeatherRepository`) only so that the real window and eligibility code ran without a Hive box; it never reads or fetches. No production Worker, no `/health`, no Open-Meteo and no other host was called: every source above was overridden at the provider level, and the run log shows no error other than the scripted "Error searching locations: x" of the failing search. The log does not record requests, so "no network" rests on the overrides and on the entry point never building the real weather, zone, geocoding or catalogue sources; it was not measured on the wire.

How the person's actions were made: the Search fields were filled through the field's own controller and `onChanged` (no keyboard); the taps on the Forecast row of plus 10 and on I Agree were synthetic pointer events through `GestureBinding` at the widget's centre (real hit testing, not a finger); the Atmospherics sheet was opened through `showAstrSheet`, as the conditions card does, and scrolled by `jumpTo`; Red Mode is the app's own `RedModeOverlay` around the screen, not the Settings switch; text size is a `MediaQuery` text scaler, not the phone's setting; the shell's nav bar is not in these scenes. Night selection: Home is drawn at 22:00 local on the chosen night (plus N days from the place's civil date, 2026-12-29), not at "now".

A harness gap found and fixed before any capture was kept: my first Home draw showed Cloud Cover as "Weather unavailable" with Retry because I had not stood in for the cache that the weather notifier reads; this was my fake, not the app, and the pictures below were taken after it was fixed.

Pictures are in this folder, named `astr-19-41-*.png` (git-ignored, local only). Plain and `-red` of each; the Red Mode set was opened as one contact sheet of eight and one of six, not each file at full size.

### 2.2 What each screen shows (iPhone 17 Pro simulator, fake sources)

| Screen and state | Plain | Red Mode |
| --- | --- | --- |
| Forecast, rows from plus 5 to plus 11 (`forecast-plus5-phone-sim`) | Seven rows, 3 Jan to 9 Jan: plus 5 to plus 10 each show a state, a cause line and "Cloud N%" (25, 70, 10, 85, 30, 45); plus 10 (Friday 8 Jan) reads "Starry skies", "Limited by cloud", "Cloud 45%" and is a pressable row. Plus 11 (Saturday 9 Jan) reads "Milky Way visible", "Limited by light pollution", `--:--` and one pill "Weather unavailable", with no tap. "Upcoming events" follows | Same rows and words, legible |
| Tap on the plus 10 row, Home (`forecast-tap-plus10-home-phone-sim`) | The tap moved to Home on that night: "Starry skies", "Limited by cloud", Cloud Cover 45%, the four time cells in one row (402 wide), VISIBILITY "Zone 3" and MOON side by side | Same words, Cloud Cover 45% |
| Atmospherics at plus 6, sheet scrolled to the air-quality note (`atmo-plus6-note-phone-sim`) | AIR QUALITY and HAZE read `--`; one note "Air quality unavailable . Haze unavailable, assuming clear air (AOD 0.05) for the selected hour" with **no Retry** under it; hourly table follows | Same, no Retry |
| Atmospherics at plus 4, same place (`atmo-plus4-note-phone-sim`) | The same note, and the small replay Retry **is** drawn under it (the night's first defaulted dark hour is inside the requested days, so a new request can fill it) | Same, Retry drawn |
| Add location after a search with no match (`addloc-nomatch-phone-sim`) | One line "No results found" under the field; "Enter coordinates manually" is offered | Same |
| Add location after a failed search (`addloc-failed-phone-sim`) | One line "Couldn't search right now"; manual entry offered | Same |
| Terms after a failed write, taken 1.7 s after the tap (`terms-failed-write-phone-sim`) | The card stays; the error toast reads "Couldn’t save your answer. Try again." (curly apostrophe); the person is not moved. A capture taken 10 s after the tap showed no toast: the toast has gone by then, as a toast does | Same toast, legible |
| Locations with a failed read (`locations-failed-read-phone-sim`) | Real notifier over a failing repository: an exclamation mark and "Locations unavailable", never "No saved locations"; Back and add buttons stay | Same |
| Location sheet with a failed read (`sheet-failed-read-phone-sim`) | "Current Location" row intact ("Location Unavailable" under it, as the fake gave no fix) and one line "Saved locations unavailable"; Select Location button | Same |
| Objects, search with every service offline, normal text (`objects-no-connection-phone-sim`) | Field holds "zzzzq"; one status "No connection" in the middle of the free space; no rows, no "No results found" | Same |
| Objects, same at 200 percent text (`objects-no-connection-200-phone-sim`) | Header wraps to two lines at the larger size; "No connection" whole, no overflow stripe | Same |
| Home at normal text (`home-phone-sim`) | "Starry skies", "Limited by the moon", Cloud Cover 15%; at 402 wide the cells are in one row and the pair side by side (the 360 and wider rule of plan 19-40) | Same |
| Home at 150 percent text (`home-150-phone-sim`, `home-pair-150-phone-sim`) | The four time cells stand two by two with whole labels (MOONRISE, MOONSET), the one pill "The Moon doesn't rise today" below them; VISIBILITY above MOON, each full width, "VISIBILITY" whole beside "Zone 3", nothing clipped; Events of today says "No events tonight" | Same arrangement |

Findings 3.3 and 3.4 are closed by plan 19-40 in the code (owner rows GAP2-3.3 and GAP2-3.4 chose two rows of two and the stacked cards); no GAP2 row says accept, so no line above is an "accepted" line and nothing here was passed on the owner's behalf.

### 2.3 What was not looked at on the simulator, and what is rendered

- **320 wide** (the OPEN-10 acceptance width) cannot be drawn on this simulator. The 320 evidence is the rendered pictures of plan 19-40, `astr-19-40-home-data-narrow[-red].png` and `astr-19-40-home-data-narrow-200[-red].png`, which are widget-rendered through a test (real fonts, fake sources, not the running app and not a device). Opened for this plan: `narrow` and `narrow-200` plain. At 320 the four cells are two by two with whole labels; at 320 and 200 percent the compact Explore button's label is cut at the bottom (see finding 3.26 below). The red and the 150 percent pictures were not opened here.
- Plan 19-40's claim for Home at enlarged text is repeated here only as far as it goes: no overflow reported and whole labels and VISIBILITY at 320/200 and 390/150 in four test scenes. This look adds the simulator at 402 wide and 150 percent only.
- The phone's own text setting (Dynamic Type), the narrow device, a real Forecast with real weather, VoiceOver and TalkBack, the Settings Red Mode switch, the shell's nav bar, Objects rows in the running app (the list with a result), the Atmospherics graph at plus 6 and plus 4 (the sheet was scrolled to its note), and every physical device stay Phase 20. Nothing in this section is a device result.
- The plan's human check (Forecast with the calendar on a night three days ahead, scroll to the last rated night and tap it, then Atmospherics at plus 6) was not made by a person: it needs the owner's phone and real weather. The simulator run above made the same steps over fake weather.

### 2.4 Mismatches with the plans and new findings

1. No screen differed from what its plan promised: plus 10 is rated and opens Home, plus 11 is static with one pill, the plus 6 note has no Retry and the plus 4 note has one, Add location says the two sentences, Terms shows the toast, the failed read of the places says unavailable, Objects "No connection" does not overflow at 200 percent, Home at 150 percent has whole labels.
2. **Finding 3.26 (plan 19-40, carried, not redesigned):** at 320 wide and 200 percent text the conditions card's compact Explore button label is clipped at the bottom (the button is a fixed 34 high; seen in the rendered `astr-19-40-home-data-narrow-200.png`) and "Cloud Cover" wraps. It was not seen on the simulator (402 wide at 150 percent shows the button whole). No layout error is reported, so no test catches it. Belongs to plan 19-40's area; open.
3. **Finding 3.27 (plan 19-39, carried, not fixed):** at 320 wide, 200 percent text and height 700 the "Loading objects" status placed directly in the Objects body overflows by 114 px in the first frames. Not looked at here (320 is not drawable on the simulator); open.
4. **Assumption carried (plan 19-38):** hours between the model's real end (about today plus 4) and the end of the requested days keep their Retry; the plus 4 picture shows that behaviour. Whether a later model run fills them is not shown by this look.
5. The Atmospherics sheet title and the status bar overlapped in my first draw because I had put the sheet in a bare Scaffold; the captures kept are of the sheet opened as the app opens it.

### 2.5 Cleanup

`flutter run` (pid 23353) and its stdin helper were stopped with SIGTERM; they were the only processes this plan started on the simulator, and no other app was touched. `tmp_19_41/` was deleted; `git status --short` shows only `.planning/state.json` (orchestrator tracking). The simulator was left booted, as it was found.
