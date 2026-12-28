# Plan 19-26 evidence: Forecast screen acceptance (UX-01, UX-02, D-09, D-10, D-19)

Date: 2026-12-28. Rules applied: no colour, gradient, size, copy, pill or one-off widget was added; `dart format` was not run; no website file changed (so no mirror or website commit); no production service was called (every capture is drawn from fixtures); nothing under `.planning` was staged by an app commit; no file under `lib/` changed.

## 1. State-to-test audit (all through `ForecastScreen`)

`FS` = `test/features/forecast/presentation/forecast_screen_states_test.dart` (new, this plan, 16 checks plus 28 opt-in captures), `FT` = `.../forecast_screen_test.dart`, `NR` = `.../forecast_night_rows_test.dart`, `UE` = `.../upcoming_events_section_test.dart`.

| State | Covering test |
|---|---|
| Loading | FS "loading: every day row and the events section show their loading pattern, never an earlier selection" (data first, then a new place: in the next frame all 7 rows are loading with no state, cause, cloud or pill, the events header has one spinner and no event row, no Retry, no empty caption); NR "a new place shows its own rows loading in the same frame", "a late reply for the previous place is dropped", "a new date starts the list at that night in the first frame" (real chain) |
| Data | FS "data: covered rows say state, cause and cloud; the seven dated event groups follow, days first" (3 covered rows, 4 beyond coverage, 7 event groups in date order after the last row, no legacy rating) |
| Stale or offline | FS "stale or offline: retained weather and events stay, with no stale badge, no toast and no extra words" (stale weather envelope, stale night state, stale events: values kept, covered rows still selectable, no `Stale`/`out of date`/`offline`/`cached` text, no toast, no status banner, no Retry, only the 4 uncovered nights carry their one pill) |
| Error | FS "error: a weather outage keeps each nights state, shows the one shared Retry and a failed date its own" (one shared Retry, rows keep `Few stars` with `Weather unavailable for this time`, two failed event dates with the failure words, Retry only on the date whose source can recover, never an empty period); FS "error: an unsupported date and a night beyond all coverage offer no Retry and are static rows"; FS "error: a place that cannot be resolved is the screen-wide error with Retry and no rows" (`Forecast unavailable`, one Retry, no rows, no events section); FT "a weather outage keeps each nights state, shows one shared Retry and recovers quietly" |
| Empty (complete empty events period) | FS "empty: a complete empty events period says its caption once, with no rows and no failure words" (`No events in these seven nights`, no failure or unsupported words, day rows unaffected); UE "an empty period, a failure, an unsupported date and a no-night date are four distinct states" |
| Polar or no night | FS "polar or no night: ..." (`No astronomical night`, no cause line, `The sky does not get dark enough` once, informational `Solstice` and the no-verdict conjunction kept, not an empty period); UE "a date with no darkness keeps its informational rows under one pill" |

Coverage and selection through the real night-keyed chain (FS group "coverage and selection over the real night-keyed chain"):

| Night | Result seen in the test |
|---|---|
| plus 5 to plus 9 (16 to 20 October) | `Cloudy`, `Cloud 100%`, no pill, pressable |
| plus 10 (21 October) | astronomical state present and not `Cloudy`, cloud null (`--:--`), one pill `Weather unavailable`, `onPressed` null |
| plus 11 (22 October) | state present and not `Cloudy`, cloud null, one pill, `onPressed` null |
| tap on plus 10 or plus 11 | no navigation, `selectedDate` unchanged |
| tap on plus 9 (Tuesday 20 October) | goes to Home, `selectedDate` is 21:00 UTC (22:00 BST) of that night |

The plan text expected plus 10 to be "a covered selectable row". It is not, and that is the known finding F1 (below). The test records what the final code does. Weather windows were not changed.

The owner named no provider staleness bug under OQ-9 (recorded as `defaults`), so there is no named regression test to look for; the generic place-change, date-change and late-reply tests are the three NR tests above.

## 2. Token guard (real output)

```
$ rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" lib/features/forecast lib/core/design/astr_event.dart lib/core/design/astr_forecast.dart --glob '!*.g.dart' --glob '!*.freezed.dart'
(no output)
exit status 1   (rg: no match)
```

`test/core/design/token_guard_test.dart` passes ("the allow-list is empty", "no old design names in test/"). The legacy rating's font weight in `forecast_screen.dart` no longer exists (plan 19-19 deleted it).

## 3. Commands (real results)

| Command | Result |
|---|---|
| `flutter analyze lib/features/forecast lib/features/events test/features/forecast` | No issues found |
| `flutter test --no-pub test/features/forecast test/core/design/token_guard_test.dart` | 74 passed, 28 skipped (the opt-in captures), 0 failed |
| `flutter test --no-pub test/features/forecast test/features/events test/core/design` | all passed |
| `ASTR_CAPTURE_DIR=.planning/ui-reviews/phase-19 flutter test --no-pub test/features/forecast/presentation/forecast_screen_states_test.dart --plain-name "evidence captures"` | 28 passed, 28 PNG files written |
| full `flutter test --no-pub --reporter expanded` | 4548 passed, 121 skipped, 7 failed (see below) |

Full-suite failures (none in files this plan touched; I changed one test file and no `lib/` file): `iss_objects_route_test.dart` (4 cases), `sky_path_test.dart` (1 case, "search, preview, move through midnight, aim, restore live time and change site"), `input_recovery_provider_test.dart` (2 cases; the known flaky file). Run alone, the three files pass (44 cases, 0 failed). They failed only in the full run, so they are load-dependent flaky tests; `iss_objects_route_test` and `sky_path_test` are new flaky names to record.

## 4. Screenshots

Running app (native simulator captures, 402 points wide, 1206 x 2622): iPhone 17 Pro, UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share the name), `flutter run -d <UDID> -t lib/tmp_capture_26/main.dart` (a temporary entry point inside the repository so `package:astr` resolves; deleted afterwards and never committed; `git status` is clean). The real `ForecastScreen` was drawn with scripted night states, a fixed weather envelope and scripted Upcoming events (London, a fixed clock of 10 November 2026 15:00 UTC); no ephemeris, event source or weather service ran. Red Mode there is the app's `RedModeOverlay` widget, not the Settings switch. The shell's navigation bar is not in the fixture. Files (gitignored, local): `astr-19-26-forecast-data-phone.png`, `astr-19-26-forecast-data-phone-events.png`, `astr-19-26-forecast-data-phone-red.png`, `astr-19-26-forecast-data-phone-events-red.png`.

Widget-rendered captures (labelled widget-rendered: real fonts, fixtures, drawn through a `RepaintBoundary` inside `tester.runAsync`; not a device and not the running app): 7 scenes (`loading`, `data`, `stale`, `error`, `empty`, `polar`, `unsupported-date`) at the phone width 390 and the narrow width 320, plain and under Red Mode, named `astr-19-26-forecast-<state>-{phone|narrow}[-red].png` (28 files). The narrow width cannot be set on the simulator, so 320 is widget-rendered only.

### What was seen

Looked at (opened and read): the four native data captures; widget-rendered `data-narrow`, `error-narrow-red`, `polar-phone`, `loading-phone`, `empty-narrow-red`, `unsupported-date-narrow`.

- Native data, phone, plain: header `Forecast`; seven day rows. Today, Wednesday and Thursday read `10 Nov · Starry skies`, `Limited by the moon` and `Cloud 20%`. Friday to Monday read `Few stars`, `Limited by light pollution`, `--:--` and the single pill `Weather unavailable` under it, inside the column. Nothing clipped. Scrolled: the last two rows, then `Upcoming events` and the date column once per date (Wed 11 Nov, Thu 12 Nov, Sat 14 Nov) beside rounded rows: `New Moon 12:00`, `Mars and Jupiter` with `Not visible`, a long informational name wrapped in three full lines with `21:00`, `Equinox 22:00`. The 13 November date (no event) is absent.
- Native data, Red Mode: the same screens in one red hue. Every state reads by its words and layout (title, date, state, cause, `--:--`, pill, tag `Not visible`); the pill and tag keep their outlines. The Forecast title had scrolled away in the scrolled-to-top red capture (the screen's header scrolls with the list, so that is its design).
- Narrow 320 data (widget-rendered): rows keep state, cause and cloud; the cause `Limited by light pollution` wraps to two lines while the trailing column (`--:--` and one pill) keeps its place; the date column becomes one line above its rows (`Wed 11 Nov`), the long name wraps in four full lines.
- Error narrow under Red Mode: a shared `Weather unavailable for this time` status with one Retry above the rows; each row keeps `Few stars`, the cause and `--:--` with the wrapped pill `Weather unavailable for this time` (two lines inside the pill); Upcoming events shows the dated failure pill `Couldn't load this information. Try again.` with the icon-only retry tile beneath, `Date not supported` as its own dated pill, and the Equinox row. Readable by words under Red Mode.
- Polar phone: `11 Nov · No astronomical night` with no cause line (also `13 Nov`, with the pill), `Cloud 20%` kept; Upcoming events: `Wed 11 Nov`, the pill `The sky does not get dark enough`, then the informational `Solstice 21:00` and `Mars and Jupiter` (no verdict).
- Loading phone: seven rows with title, date and a spinner each, no value; `Upcoming events` with one spinner and no row.
- Empty narrow under Red Mode: day rows unchanged, `Upcoming events` then the single caption `No events in these seven nights`, no pill and no row.
- Unsupported date narrow: `Wednesday 11 Nov` with `--:--` and the pill `Date not supported`, no state and no cause line; Upcoming events has `Date not supported` once under `Wed 11 Nov` and the Equinox row under `Thu 12 Nov`.

Not individually opened: the other 18 widget-rendered captures (the phone and Red Mode variants of the same scenes; `stale-*` was not opened).

Not looked at: the narrow width and 200 percent text on the simulator (only widget-rendered and tested), a finger tap on a row or on Retry, Home after a tap, the Settings Red Mode switch, the shell's navigation bar, the real chain with real weather and the JPL ephemeris on the simulator, a rated or windowed event row on the simulator (the fixtures give only informational and `Not visible` rows), any physical device, TalkBack and VoiceOver.

## 5. Date column and large text at the narrow width (tests)

At 320 wide and text scale 2.0 (screen-level tests in FS): no overflow exception for any row shape (covered, no night, unsupported date, uncovered); every row rectangle lies inside 0 to 320; the full cause line is laid out (`didExceedMaxLines` false); the pill and the cloud value are at most 144 wide (the column cap); the Upcoming events date column appears once per group (`Nov` seven times), each of its cells on one line, and none overlaps an event row (which holds its mark and its map control); the date sits above its rows in the narrow form; a long event name is in the tree in full, wraps to several lines with no ellipsis; seven dates across the 2026-10-25 daylight-saving change stay in date order with `23:00` twice then `22:00` five times; the screen has only vertical scrollables, a horizontal drag moves nothing and a vertical drag scrolls.

These tests use the default test font (a square-glyph font, wider than the real one), so the narrow checks are conservative. They do not exercise the map control's own rectangle (the fixture's rateable row has none), so "no collision with the map control" is proved only as "no collision with the row that contains it".

## 6. Defects and design fixes (D-10)

No in-scope design defect was found in the captures, so no design fix was made and no website, docs or mirror file changed. Findings the owner can see (not fixed here):

- **F1 (known, 19-24 and 19-19).** The plus 10 night is only partly inside the retained weather. Final Forecast: the row shows the astronomical state (not `Cloudy`), `--:--`, one pill `Weather unavailable`, and is static (cannot be selected). UX-01 (a night beyond weather coverage is a static row with the astronomical state, `--:--` and one pill) and OQ-3 (every night with usable weather is rated) are not contradicted. The must-have wording of this plan (D-19: nights between plus 5 and plus 10 have weather and a verdict) is contradicted for plus 10 alone: it has a verdict (astronomical, cloud-free) but no usable weather. The verifier should route this: a weather-window change (not made here) would make plus 10 selectable; otherwise the owner accepts plus 10 as static and D-19's wording changes. A consequence: the last selectable night can never be selected from Forecast.
- **Day-offset words (19-23).** An Upcoming events row's window words come from the shared Objects projection and count days from the selected night (`from 23:00 tomorrow`, `in 3 days`) beside a date column that already names the date. Not changed: it is the shared projection used by Objects, so changing it would reach another screen. Owner decision needed.
- **Retry keeps its pill until the answer (19-23).** A same-key reload is quiet, so after Retry the failure pill and the icon tile stay until the source answers, on Forecast and Home alike. Pre-existing.
- **The failed date's Retry is an icon-only tile under its pill (19-23).** Its accessible name is `Retry, <full date>`; the screen-level shared Retry carries the word. Design-system choice, not changed.
- **Any pending date blanks Upcoming events (19-23).** Chosen over a half-drawn list.
- Open findings from other plans, not for this plan: Objects 320/200 percent overflow, Home 320 labels, Add location failure not shown, failed saved places read as empty, Terms accept failure invisible.
