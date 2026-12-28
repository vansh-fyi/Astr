# Plan 19-27 evidence: Settings, Locations and Add location acceptance (UX-02, D-09)

Date: 2026-12-28. One production file changed (`locations_screen.dart`, one layout defect, section 5); everything else is tests and this file. No copy, colour, pill, size or one-off widget was added; no `dart format` was run.

Test files: `PS` = `test/features/profile/presentation/profile_screen_test.dart`, `LS` = `.../screens/locations_screen_test.dart`, `AS` = `.../screens/add_location_screen_test.dart`, `OS` = `.../widgets/location_options_sheet_test.dart`, `NEW` = `.../screens/locations_states_test.dart` (added by this plan).

## 1. Settings: state-to-test table

| State | Status | Covering test |
|---|---|---|
| Data | applicable | PS "data: the Red Mode row, the Locations row, the three link rows and the version line are all there"; PS "Settings toggles Red Mode once and exposes legal rows without donation" (the one earlier test, kept) |
| Toggle changes provider and screen | applicable | PS "the toggle reflects the provider and a tap changes both the provider and the screen" |
| Locations row | applicable | PS "the Locations row pushes /settings/locations" (real GoRouter) |
| Link rows | applicable | PS "each link row opens its own address and nothing else" (url_launcher channel mocked; the three addresses asserted in order) |
| Error (the one failure path, the version lookup) | applicable | PS "error: a failed version lookup reads the plain app name, with no invented text, and does not throw". The platform channel is made to throw `PlatformException`, a precondition asserts the lookup really fails, then the screen reads `Astr` with no `Astr v`, no `unavailable`, no `Unknown`. It runs first in the file because `PackageInfo.fromPlatform` caches its first success and has no reset. |
| Narrow, large text | applicable | PS "at 320 wide and 200 percent text the rows reflow without overflow" |
| Loading | not applicable | Nothing on Settings is fetched; the version line shows `Astr` until the lookup answers, which is the same words as its failure and is not a loading state. |
| Stale or offline | not applicable | No value on the screen comes from a network or a saved copy. |
| Empty | not applicable | The five rows are fixed; nothing is listed. |
| Polar or no night | not applicable | Nothing on the screen is tied to a night or a place. |

## 2. Locations and Add location: state-to-test table

### Locations

| State | Covering test | Status |
|---|---|---|
| Loading | NEW "loading: the spinner and "Loading locations", and nothing else, until the read answers"; NEW 320 wide / 200 percent "loading status"; LS "empty Locations offers Add location" (first frame, incidental) | added (was only incidental) |
| Data | LS "Locations shows named places, the Pinned pill and options, with no Stale pill"; NEW "data: one row per place with its coordinates, the Pinned pill only on a pinned place, no status" | existing, one added |
| Stale | LS (same test: the place is long unviewed, `UserLocationsNotifier.isStale` is true and no Stale word is drawn) | existing. Staleness is deliberately not drawn. |
| Offline | not applicable | Locations reads the phone's own SQLite database; there is no network and no offline state. |
| Error | LS "Locations reports a repository error"; NEW "error: a read that throws is "Locations unavailable" with no Retry, pill or sentence of its own" (the full word inventory is the heading, the status mark `!` and the words) | existing, one added |
| Empty (no saved places) | LS "empty Locations offers Add location"; NEW "empty: no saved places is "No saved locations" with the one Add location action, and no pill" | existing, one added |
| Narrow (320, OPEN-10) and 200 percent text | NEW "at 320 wide and 200 percent text the long names and the options tiles wrap with no overflow", plus the loading, error and empty statuses at 320 / 200 percent | added |
| Polar or no night | not applicable | No time or night appears on the screen. |

### Add location

| State | Covering test | Status |
|---|---|---|
| Loading while searching | NEW "loading: while the search is out the one "Searching" status shows, and goes when it answers" | added |
| Data with results | AS "search selects a result and fills manual fields" | existing |
| Data, starting screen | NEW "data: the starting screen is the heading, the search field and "Enter coordinates manually"" | added |
| Edit | AS "edit prefills fields and names the Update action" | existing |
| Validation | AS "manual entry validates empty and invalid latitude" | existing |
| Offline or server failure | NEW "error and empty: offline or server failure shows no sentence, status line or pill, and manual entry stays offered" | added. **Finding 1: no presentation** (section 4). |
| Error (repository throws) | NEW "... a repository that throws ..." | added. Same finding. |
| Empty results | NEW "... a search with no match ..." | added. Same finding. |
| Narrow (320) and 200 percent text | NEW three tests: results, manual fields and the N S E W choices; the Searching status and the start screen; edit mode | added |
| Polar or no night | not applicable | Nothing on the screen is tied to a night. |

### Options sheet

OS covers Delete, Cancel, Pin and the nearby selected place. Added: NEW "at 320 wide and 200 percent text the title, the coordinates and the three rows wrap with no overflow".

## 3. Token guard (Matrix B)

```
rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" lib/features/profile/presentation lib/features/context/presentation --glob '!*.g.dart' --glob '!*.freezed.dart'
```

Result: no output, exit status 1 (no match), run before Task 1 and after the Locations change. `flutter test test/core/design/token_guard_test.dart` passes.

## 4. Findings for the owner (not changed, nothing invented)

1. **Add location says nothing for a failed or empty search.** A search that fails (offline, server error, an exception) or finds nothing clears the results and the screen returns to its starting words; the failure is only a `debugPrint`. There is no word for either state. Adding wording is a new status line or pill, so it was left for the owner. The new tests pin that no word is added until the owner decides.
2. **A failed read of the saved places shows "No saved locations", not "Locations unavailable".** `UserLocationsNotifier._loadLocations` folds a repository `Left` into an empty list, so "Locations unavailable" is reached only when something throws. A real read failure therefore reads as an empty list with an Add location action. Not changed (provider behaviour, not a screen presentation); no test pins it.
3. **A place name truncates with an ellipsis at 320 wide when the row also has the Pinned pill** ("Test Dark ..." in `astr-19-27-locations-data-narrow.png`; "Test Lake With A L..." without a pill, because the options tile takes the width). This is `AstrListRow`'s default one-line title; the existing option `titleMaxLines: null` would show the whole name. Left as is: it is the design system default and the full name is on the options sheet, but it is the only identity of the row, so the owner may want it.
4. Under Red Mode the outline `Enter coordinates manually` button and the options tiles read dimmer than the rest of the screen (still legible in the captures; the words and glyphs are present). Observation only.

## 5. Defect found and fixed

**A pinned Locations row overflowed at large text.** At 320 wide the pinned row's `Pinned` pill and options tile were a `Row` inside the row's trailing `Wrap`, which cannot wrap its own children, so at 150 percent text the row overflowed by 17 pixels and at 200 percent by 47. Probe (before the fix, 320 wide): scale 1.0, 1.5, 2.0 with a pinned place gave no overflow, 17 px, 47 px; unpinned gave none at any. Fix (commit `d00925db`): the pill and the tile are direct children of a `Wrap` with the same `AstrSpace` spacing, so they wrap instead of overflowing. No design-system file, no colour, size or copy changed, so no website commit. Regression test: NEW "at 320 wide and 200 percent text the long names and the options tiles wrap with no overflow" failed with the 47 px overflow before the fix and passes after.

## 6. Looking at the screens (Matrix C and D)

Running app: the full app would call the production Worker (forbidden here), so the real `ProfileScreen`, `LocationsScreen` and `AddLocationScreen` were drawn with fixed test places (Test Dark Site, Test Hill, Test Lake With A Long Name; fake search results) by a temporary entry point outside `lib` (deleted, never committed), on the iPhone 17 Pro simulator selected by UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share the name), launched with `flutter run`, the scene switched through a file. Add location's results appeared by calling the Search field's own `onChanged` (no keyboard). Red Mode there is the app's own `RedModeOverlay` widget around the screen, not the Settings switch. T-19-32: no saved place of the owner was used. The PNG files are gitignored in this folder and exist locally only.

Native simulator captures (402 wide, 1206 x 2622), each plain and `-red`:

- `astr-19-27-settings-data-phone-sim[-red].png`
- `astr-19-27-locations-data-phone-sim[-red].png` (taken after the fix)
- `astr-19-27-add-location-data-phone-sim[-red].png`

Widget-rendered captures (labelled widget-rendered: real fonts, fake sources, drawn through a `RepaintBoundary` inside `tester.runAsync`; not a device and not the running app), phone width 390 and narrow width 320, each plain and under Red Mode (`-phone`, `-phone-red`, `-narrow`, `-narrow-red`), written by `ASTR_CAPTURE_DIR=... flutter test ... --plain-name "evidence captures"`:

- `astr-19-27-settings-{data,error}-<width>[-red].png`
- `astr-19-27-locations-{data,loading,error,empty}-<width>[-red].png`
- `astr-19-27-add-location-{start,results,searching,failed,noresults,manual}-<width>[-red].png`

48 files.

Looked at: native settings-data (plain and red), locations-data (plain, and red after the fix), add-location-data-red from a first simulator run (those first files were later overwritten by same-named widget captures and re-taken; the re-taken plain add capture and the re-taken settings and locations plain captures other than the ones listed were not reopened); widget-rendered locations-data-narrow-red, locations-error-narrow-red, locations-empty-phone-red, locations-loading-narrow, add-location-manual-narrow, add-location-searching-phone, add-location-failed-narrow-red, add-location-results-narrow-red, settings-error-narrow-red.

Seen: Settings has the Red Mode row with its toggle, Locations, the three link rows and `Astr v1.0.0 (1)`; with a failed lookup the line reads `Astr`. Locations shows the header (back tile, title, plus tile), place rows with the pin glyph, name, coordinates, `Pinned` pill and options tile; loading reads `Loading locations` under a spinner, the error reads `Locations unavailable` under a `!`, the empty state `No saved locations` with an `Add location` button. Add location shows the search field with results as rows, `Searching` under a spinner while out, the starting screen with `Enter coordinates manually` after a failed or empty search (no extra word), and manual entry with Name, Latitude, Longitude, N S E W choices and `Save Location`. At 320 wide the title `Add Location` wraps to two lines beside the back tile. No clipped text or overflow in any opened image except finding 3 (ellipsis, by design). Every state reads by its words under Red Mode; the loading and error states are told apart by the spinner or the `!` and by the words, not by colour.

Not individually opened (generated by the same code): the remaining widget-rendered captures. Not looked at in the running app: the narrow width natively (the simulator cannot be resized), the state screens natively (loading, error, empty, failed search), manual entry natively, the options sheet visually, the Settings switch driving Red Mode, the keyboard, a physical device, TalkBack, VoiceOver.

## 7. Commands and results

| Command | Result |
|---|---|
| `flutter test --no-pub test/features/profile/presentation/profile_screen_test.dart` | 7 passed |
| `flutter test --no-pub test/features/profile test/core/design/token_guard_test.dart` | 103 passed, 4 skipped (the opt-in capture group), 0 failed |
| `flutter analyze test/features/profile/presentation/profile_screen_test.dart` | No issues found |
| `flutter analyze lib/features/profile` | 202 issues, all info (always_specify_types and similar) in files this plan did not rewrite; the `locations_screen.dart` change adds none that I could identify, but I did not diff the count against a clean baseline |
| `flutter analyze` of the new test file | info-level style only (missing type annotations, directive order), no warning or error |
| whole repository `flutter test --no-pub` (expanded reporter) | 4322 passed, 42 skipped, 0 failed (the earlier known flaky `input_recovery_provider_test` passed this run) |
| `git status --short` after the three task commits | clean |

Checks not run: a physical device, TalkBack, VoiceOver (Phase 20); the Settings switch driving Red Mode on the simulator; the narrow width natively.
