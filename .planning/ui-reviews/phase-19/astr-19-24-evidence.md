# Plan 19-24 evidence: Home, the graphs and the Atmospherics sheet acceptance (UX-02, D-09, D-10, D-19)

Date: 2026-12-28. Rules applied: no colour, gradient, size, copy, pill or one-off widget was added; no `dart format` was run; nothing was staged under `.planning` by an app or website commit; no production service was called (captures are drawn from fixtures).

## 1. State-to-test audit

`HS` = `test/features/dashboard/presentation/pages/home_screen_states_test.dart` (new, plan 19-24), `HT` = `.../pages/home_screen_test.dart`, `SH` = `.../widgets/home_sky_hero_test.dart`, `EV` = `test/features/events/presentation/events_of_today_test.dart`, `CC` = `.../widgets/conditions_card_test.dart`, `AS` = `.../widgets/atmospherics_sheet_test.dart`, `CG` = `.../widgets/conditions_graph_test.dart`, `AW` = `.../widgets/air_quality_words_test.dart`.

### Home (incl. Events of today)

| State | Covering test |
|---|---|
| Loading | HS "loading: every region shows its own loading pattern and no earlier value" (hero Reading the sky, cloud cell loading, Events header with one spinner, no rows, no caption, no failure words, no picture); SH "while the verdict loads the hero says so"; EV "loading is the header with a spinner and no rows"; HT "a new place removes the previous sky background and verdict in the same frame" |
| Data | HS "data: the hero, the conditions card, the card pair and the Events of today rows"; HT "Home arrangement" group (hero share, f8/f21/f34 spacing) |
| Stale or offline | HS "stale or offline: retained values stay, with no stale badge and no toast" (verdict, cloud and event retained; no Stale, no out-of-date sentence, no toast); SH "a usable verdict from stale inputs stays quiet: no badge (D-10)"; HT "with the internet off the verdict area is visible: No verdict, the line and a wide Retry" |
| Error | HS "error: the hero says No verdict with Retry, the cloud cell and the events each fail in their own words" and "error: a coverage failure that cannot recover offers no Retry"; SH Retry, withheld and thrown cases; EV recoverable and non-recoverable failure; CC "a weather failure shows the cloud bar error, not 0%" |
| Empty (no events) | HS "empty: a computed night with no events shows the caption and no rows"; EV "empty is the caption alone" |
| Polar or no night | HS "polar or no night: the hero says there is no astronomical night and Events keeps informational rows"; SH "polar day says there is no astronomical night"; EV "a night with no darkness keeps informational rows under the one no-night pill" |
| Narrow (OPEN-10, 320) | HS "every state of Home fits the narrow width (320) with nothing reported" (data, empty, error); EV "forty rows at text scale 2.0 and 320 wide ..." |

No row was left uncovered. `home_screen_test.dart` needed no change (the Events swap was already followed by 19-16).

### Graphs (ConditionsGraph and its frame in the sheet)

| State | Covering test |
|---|---|
| Loading | AS "loading: the empty plot with the spinner, and Loading... seen but announced once, by the spinner"; "no night, a failed night and a pending night stay distinct" |
| Data | CG "ConditionsGraph renders cloud cover data", "certified moonrise markers" group; CG (new) "at 390 / 320 wide and text scale 1 / 2 ... token height, draws with no exception"; AS "an open sheet drops the previous place ..." |
| Stale or offline | CG (new) "without a cloud line (weather unavailable or stale hours not given) ..."; AS "a weather outage keeps the astronomy, the graph and a local Retry" |
| Error | AS "a missing night keeps the empty frame and one pill" group (failed night, with and without Retry); "a recoverable failure: one Retry runs the night again ..." |
| Polar or no night | AS "no night, a failed night and a pending night stay distinct" ("No night on this date"); "night outcomes stay distinct through date changes" |
| Empty | not applicable: no data is the unavailable state (the empty plot is the error and no-night state above) |
| Narrow and 200 percent | CG (new) at 320 and scale 2; AS (new) "at 320 wide and 200 percent text the whole sheet reflows with no overflow, in data and beyond the air quality"; AS existing "at 200% text in a narrow sheet the pill and its Retry wrap ..." |
| Time labels (found in the running app) | CG (new) "the first and last time labels sit f8 inside the plot, so the frame corner never clips them" (fails without the fix: expected 8.0, actual 0.0) |

### Atmospherics sheet

| State | Covering test |
|---|---|
| Loading | AS "loading shows both readouts as Loading, with no statement and no Retry" (air quality); "is loading while the zone for the place is pending"; "an open sheet drops the previous place in its first frame" |
| Data | AS "a covered hour adds AIR QUALITY and HAZE after the four readouts"; AS (new) "plus 3, inside the air quality: both cells keep their values and no pill is drawn" |
| Stale or offline | AS "a stale reading keeps both readouts and states when it was updated, with no Retry"; "a weather outage keeps ..." |
| Error | AS "a recoverable failure shows -- in both cells with one statement and a Retry"; "an unsupported date shows both cells as -- ..." |
| Polar or no night | AS "no night, a failed night and a pending night stay distinct"; "a missing Moon curve on a valid night ..." |
| Empty | not applicable (same reason) |

### Range and aerosol limit (D-19), new in AS

- "plus 10: the sheet and its graph read that night's weather, and nothing says it is missing" (HUMIDITY 60%, TEMP 15°C, cloud line and 12 hourly rows for the night of 11 January, today being 1 January).
- "the retained weather window holds the whole night of minus 10 and the evening of plus 10, and offers no plus 11". The calendar's own bound test is `test/app/router/night_picker_sheet_test.dart` "today plus 10 and minus 10 are selectable; plus 11 and minus 11 are disabled" (already present).
- "plus 6, beyond the air quality: both cells are -- with one short pill in the statement words, and no aerosol number": the real repository path, held data ends on the evening of the 5th; AIR QUALITY and HAZE read `--` with their info buttons, exactly one statement pill, whose words equal what `AirQualityWords.statement` builds for that input; no `0.12`, no `42`, no "Stars dimmed"; the night's weather is still shown.
- "the verdict for a night at plus 6 is partial on the default optical depth, never unavailable": `AirQualityEligibility.aod550At` returns null for every hour of that night, so `SkyVerdictCalculator.compute` gives a verdict with a state and `aerosolDefaultedHours == darkHours` (greater than 0); the night inside the data gives 0.
- `air_quality_words_test.dart` was not changed: the words for a missing hour are already pinned there ("a recoverable failure names both missing values and offers Retry"), and the sheet test above proves the sheet uses them.

## 2. Findings, not fixed (owner decisions needed)

**19-24-F1: the night of plus 10 is not fully inside the retained weather window.** `weatherWindow` ends at the local midnight that opens day plus 11 (end exclusive, as 19-05 and `docs/runtime-contracts.md` say). The night of plus 10 runs from the evening of day plus 10 to about 06:00 of day plus 11, so its hours after that midnight are "unsupported" for `WeatherGuidanceEligibility`. Probe at London, now 2026-12-28 12:00 UTC, window 2026-12-18 00:00 to 2027-01-08 00:00, night 17:00 to 07:00: plus 0, plus 9 and minus 10 evaluate `usable: true`; plus 10 evaluates `usable: false, reasons: [unsupported]`. Effect: the night of plus 10 can only be the cloud-free state with a Weather unavailable pill, and its graph draws the evening hours only; OQ-3 and D-19 say it is rated like the others. Two ways to fix it, both outside this plan's files and both contract changes: (a) end the window one day later (local midnight of day plus 12; the request already holds `forecast_days` 12, so it covers it; docs `runtime-contracts.md`, `weather-clouds.mdx` and `observer_timezone_test.dart` state 21 days and would change); (b) rate the covered hours only. A skipped test in `atmospherics_sheet_test.dart` states the wanted behaviour ("plus 10: every hour of the night is inside the retained weather window"); unskipped it fails (`2025-01-12 00:00:00.000Z` expected inside). It is also in `.planning/WINDOWS.md`.

**19-24-F2: a Retry sits beside the air-quality pill for a night beyond the data.** At plus 6 the failure is the "not yet" kind (`AirQualityUnavailableFailure()` with `retryable: true`), so `AirQualityWords.statement` offers Retry (probe: one `AstrBusyAction`). It asks the repository to refresh once; it can never produce an hour the provider does not publish (and inside 3 hours of the last fetch it does nothing at all, as the Phase 13 rule WR-02 already says for a hole inside the window). D-19 says the cells read the placeholder with the one short pill; it does not say there is a Retry. The fix needs a rule for when a missing hour is "beyond the provider's horizon" (so unsupported, with no Retry), which is a design and data decision. In `.planning/WINDOWS.md`.

**19-24-F3: at 320 wide the conditions card's time cells break MOONRISE and MOONSET mid-word** (MOONRIS / E, MOONSE / T) in the four-across row on Home (`astr-19-24-home-data-narrow.png`, `...error-narrow-red.png`). Sunrise and Sunset fit; the same cells in the sheet (wider cells) fit. The fix is in `AstrConditionsCard` (a design-system component) and needs a design choice (smaller tracking, two rows, or another form); I did not choose one.

**19-24-F4: at 320 wide the Home visibility card label is truncated** ("VISIBILI..." beside the Zone 4 pill; the card is 132 wide). Same kind of decision (the card is documented as a fixed card with an open large-text question in `visibility-card.mdx` and `moon-card.mdx`).

**Text at 150 percent and above overflows the Home card pair** (probe on the data state: 390 wide at 1.5: 13 px on the bottom; 320 at 1.5 and 2.0: several overflows). Already stated on the website as an open owner question ("at large text its words are not given more room"). Home was therefore tested at 320 with normal text, not at 200 percent.

## 3. Defect found in the running app and fixed (D-10)

**Time labels clipped by the frame corner.** On the simulator the Atmospherics graph read `5:57` for `15:57` and `08:0` for `08:05` (`AstrGraphFrame` clips to a radius of f21 and the first and last labels started and ended on the plot edge). Fix, website first, as the pipeline asks: `website/content/flutter/astr_graph.dart` (`paintTimeLabels`: first label starts f8 inside, last label ends f8 inside), `website/src/components/app/app-graphs.tsx` (the two label rows, so React matches), `website/content/components/graph-primitives.mdx` (one sentence), then the byte-for-byte copy to `lib/core/design/astr_graph.dart`. Only `ConditionsGraph` and `AstrGraphEmpty` use `paintTimeLabels`, so no other screen changed. The test in `conditions_graph_test.dart` records the label positions with `TestRecordingCanvas` and fails without the fix. After the fix I looked at the simulator again: `15:57` and `08:05` are whole, plain and under Red Mode.

Commands: `cd website && npm run sync` (copied 147 files, no change), `npm run check` (every line `ok`, exit 0), `npx tsc --noEmit -p .` (no output). The website change is its own commit.

## 4. Token guard (Matrix B)

```
rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" lib/features/dashboard/presentation lib/features/events/presentation lib/features/context/presentation lib/app/router --glob '!*.g.dart' --glob '!*.freezed.dart'
```

Result: no output, exit status 1, run at the start of Task 1 and again at the end. `test/core/design/token_guard_test.dart` passes (inside `test/core/design`, 1886 passed, 58 skipped, with `test/features/dashboard` and `test/features/events`).

## 5. Looking at the screens (Matrix C and D)

Running app: the full app would call the production Worker, so the real `HomeScreen` and the real `AtmosphericsSheet` were drawn from fixtures by a temporary entry point (`tmp_capture_24/main.dart` inside the repository so `package:astr` resolves, deleted afterwards, never committed) on the iPhone 17 Pro simulator, UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share the name), `flutter run -d <UDID> -t ...`, scene switched through a host file. The fixture is London, the device clock, fixed fake weather (22 percent cloud), zone 4, a fixed air-quality reading and a fixed verdict; the astronomy (night, Moon curve, sunrise and moonrise times, Moon phase) is the real bundled JPL kernel. Red Mode there is the app's `RedModeOverlay` widget, not the Settings switch. The shell's nav bar is not in the fixture.

Native simulator captures (402 wide, 1206 x 2622): `astr-19-24-home-data-phone-sim.png`, `...-sim-red.png`, `astr-19-24-atmospherics-data-phone-sim.png`, `...-sim-red.png`. (The graph is the sheet's graph; the same picture shows it.)

Seen: Home shows the hero (Starry skies, Limited by light pollution, Best time: 20:00 - 02:00), the Tonight card (12 dark hours, Cloud Cover 22%, Sunrise 08:05, Sunset 15:57, Moonrise 22:06, Moonset 10:43) and the Visibility (Rural Sky, Zone 4) and Moon (74 percent, Waning Gibbous) cards; Events of today is below the first screen and was not looked at natively. The sheet shows the legend, the graph with Prime View and Moon Rise pills, the time labels, the four time cells, and the first four readouts, with AIR QUALITY and HAZE cut by the screen bottom. Under Red Mode every label, pill and value stays readable by its words (the legend's four dots become one hue and are told apart by their words; the NOW and Moon rise marks keep their shape).

Widget-rendered captures (labelled widget-rendered: real fonts, fake sources, drawn through a `RepaintBoundary` inside `tester.runAsync`; not a device and not the running app). Phone 390 and narrow 320, plain and under Red Mode (`-phone`, `-phone-red`, `-narrow`, `-narrow-red`). Written by `ASTR_CAPTURE_DIR=.planning/ui-reviews/phase-19 flutter test ... --plain-name "evidence captures"`:

- Home, 1500 high so Events of today is in the picture: `astr-19-24-home-{loading,data,stale,error,empty,polar}-<width>[-red].png` (24 files). `astr-19-24-home-data-phone.png` is therefore the widget-rendered picture; the native one is `...-sim`.
- Atmospherics sheet: `astr-19-24-atmospherics-{data,loading,error,stale,polar,aerosol-plus6}-<width>[-red].png` (24 files; `atmospherics-data-phone.png` is widget-rendered, the native one is `...-sim`).

Looked at: native sheet before and after the fix, native Home plain and red, `home-data-narrow`, `home-error-narrow-red`, `home-polar-phone`, `atmospherics-aerosol-plus6-phone`, `atmospherics-error-narrow-red`. What they show: Home error reads No verdict, "Weather unavailable for this time" and Retry; the cloud cell reads Weather unavailable with Retry; Events of today reads "Couldn't load this information. Try again." with the small retry tile; polar reads "No astronomical night", "The Sun stays above -18 degrees all night", the Tonight card reads "No astronomical night", and Events keeps the Solstice row under the one pill "The sky does not get dark enough tonight"; the sheet at plus 6 reads `--` in AIR QUALITY and HAZE with their info buttons, one pill "Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour", the replay tile beside it (finding F2), and the weather rows below. Every state reads by its words under Red Mode. In the Home captures the four times, the Moon and the facts line read as loading ("Sky data is missing", spinners, "Loading...") because the fixture never answers the day's events; that is the fixture, not a result.

Not individually opened: the other 41 widget-rendered captures. Not looked at: Events of today in the running app, the narrow width on the simulator (it cannot be resized), the Home states (loading, error, empty, polar) on the simulator, the sheet below its first screen on the simulator, the Settings Red Mode switch, the keyboard, any device, TalkBack, VoiceOver.

The PNG files are gitignored in this folder and exist locally only.

## 6. Commands and results

| Command | Result |
|---|---|
| `flutter analyze lib/features/dashboard lib/features/events` | 45 infos, 0 errors, 0 warnings, none in a file this plan changed; exits 1 on infos, so the plan's `&&` chain was run with `--no-fatal-infos` |
| `flutter analyze` of the three test files and `lib/core/design/astr_graph.dart` | no issue in any of them (`lib/core/design`: 5 pre-existing infos elsewhere) |
| `flutter test --no-pub test/features/dashboard/presentation/pages test/core/design/token_guard_test.dart` | all passed (28 tests in the two) |
| `flutter test --no-pub test/features/dashboard test/features/events test/core/design` | 1886 passed, 58 skipped (the opt-in captures and one open-finding test), 0 failed |
| whole repository `flutter test --no-pub` | 4431 passed, 93 skipped, 1 failed: `input_recovery_provider_test.dart` "inputRecoveryProvider weather that failed offline recovers by itself when the connection returns" (the known flaky test) |
| the capture runs (`ASTR_CAPTURE_DIR` set) | 24 + 24 captures written, all passed |
| `cd website && npm run sync && npm run check` | 147 copies, all checks `ok`, exit 0 |

Flaky: in an earlier run of `test/features/dashboard` a second test also failed once, `input_recovery_provider_test.dart` "inputRecoveryProvider leaving the foreground stops recovery; a resume tries once at once"; both passed in two isolated runs of that file.

Mutation checks: with the label fix reverted (`lib/core/design/astr_graph.dart` as before) the new label test fails (`Expected: <8.0> Actual: <0.0>`); with the skip removed the plus 10 window test fails. Not mutation-checked: the six Home state tests (each asserts words and widget state that the existing region tests also pin).

Checks not run: a physical device, TalkBack, VoiceOver, the Settings Red Mode switch, the narrow width on the simulator, the production Worker or Open-Meteo.
