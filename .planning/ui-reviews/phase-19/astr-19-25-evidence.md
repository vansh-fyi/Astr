# Plan 19-25 evidence: Objects and object detail acceptance (UX-02, D-09)

Date: 2026-12-28. Phase 18 guardrails applied: no screen was changed, no copy, colour, pill or widget was added, no `dart format` was run. The only files changed are tests (`objects_acceptance_states_test.dart`) and this file.

## 1. State-to-test audit

Test files: `OD` = `test/features/catalog/presentation/screens/object_detail_screen_test.dart`, `CS` = `.../screens/catalogue_search_screen_test.dart`, `CSW` = `.../widgets/catalog_screen_test.dart`, `OLI` = `.../widgets/object_list_item_test.dart`, `VP` = `.../providers/catalogue_visibility_provider_test.dart`, `VG` = `.../widgets/visibility_graph_widget_test.dart`, `NEW` = `.../screens/objects_acceptance_states_test.dart` (added by this plan).

### Objects

| State | Covering test | Status |
|---|---|---|
| Loading (category list) | NEW "loading: the category list is "Loading objects" while the repository has not answered" | added (was uncovered at screen level; only the component in `test/core/design/astr_feedback_test.dart` had it) |
| Loading (Popular metadata) | NEW "loading: the Popular metadata not yet read is the same "Loading objects"" | added |
| Loading (search) | CS "a confirmed miss is claimed only inside the declared complete scope, by name" (spinner alone before the pause) | existing |
| Loading (row verdict) | CS "an observer change shows the new night at once and a late answer for the old one never appears" (`Checking visibility`, quiet) | existing |
| Data | CSW "an empty field lists the chosen category, and choosing another changes the list", "typing shows the matching rows, and hides the tabs"; CS "identity first, then one result: the row and the detail it opens agree as the clock crosses the window"; NEW "data: a category with objects lists them and no status" | existing, one added |
| Stale | VP "a saved forecast is disclosed in the one pill only when it is stale, with its age", "a forecast that ages from fresh to stale with no refresh gains its saved-copy disclosure without a new geometry (CR-01)"; CS "a forecast gap keeps the clear-sky answer and says clouds are not included on both surfaces" | existing |
| Offline | NEW "offline: with every service offline and no local match the one status is "No connection"" | added (`CatalogueBodyKind` had no test anywhere) |
| Error | NEW "error: a category list that cannot be read is "Objects unavailable" with the reason", "error: Popular metadata that cannot be read is "Objects unavailable", not an empty search", "unavailable: with every service failing and no local match the one status is "Couldn't search right now"" | added |
| Error (verdict) | VP "a failed geometry is a typed calculation failure with a Retry, and is never remembered" | existing |
| Empty (no results) | CSW "a query that matches nothing says only "No results found""; CS confirmed-miss test above | existing |
| Empty (no objects in a category) | NEW "empty: a category the catalogue lists nothing for is "No objects found", not a failure" | added |
| Polar or no night (rise and set on a row) | OLI "a confirmed absence and a whole day are stated as answers for the date" (whole day above); NEW "a whole day below the horizon reads Stays below the horizon, never a time" | existing, below added |
| Night-keyed verdict (D-11) | NEW four tests, see section 3 | added |

### Object detail

| State | Covering test | Status |
|---|---|---|
| Loading | OD "the first load is loading"; "pending events are loading cells, never --:--"; "the identity shows in the first frame while every other region is loading, each with its own pill" | existing |
| Data | OD "name, type and magnitude show"; "times and the offset are the observed place's, not the phone's"; "a settled position reads in degrees with its compass word..."; "a known brightness with a position shows the shared verdict with its reason, never a promise" | existing |
| Stale | OD "the card for a saved cloud forecast is its own state, with its own words and at most one pill" (progressive group, case `a saved cloud forecast`) | existing |
| Offline | OD "a transport failure is unavailable with Retry, and the spinner alone while retrying" (the offline case, words `No connection`) | existing |
| Error | OD "unreadable data is an error with Retry and is not "not found""; "a failure that would fail again has no Retry"; "a recoverable failure offers one Retry beside the pill..."; "a position that cannot be had is --:-- with its one pill..." | existing |
| Empty (not found) | OD "a seed miss says the bundled catalogue does not list it, without Retry or an absence claim"; "evidence-backed absence is "Object not found"" | existing |
| Polar or no night (rise and set) | OD "a confirmed whole day above the horizon..." and "a confirmed absence is --:-- ..." (existing); NEW "a confirmed whole day below the horizon: --:-- in both cells and one pill that says so for today", "the same polar day on another date says so for the date, not for today", "neither a rise nor a set on a day that is not a whole-day state is two --:-- and one pill", "at 320 wide and 200 percent text the polar day still reads whole, with the pill inside the column"; no night for the graph: VG "no night is a quiet empty state with no Retry" | existing, polar below added |

No row is uncovered. The polar tests assert both cells `--:--`, the spoken words, exactly one info pill under the cells, no `NN:NN` text anywhere under the cells, no status block and no Retry.

## 2. Token guard (Matrix B)

Command (from the plan, hex narrowed to 6 and 8 digits):

```
rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" lib/features/catalog/presentation --glob '!*.g.dart' --glob '!*.freezed.dart'
```

Result: no output, exit status 1 (no match). Run again at the end of the plan: same.

## 3. Night-keyed visibility and plus 10 (D-11)

NEW tests (real `VisibilityRig`, real sample set, fake sky and weather):

- "plus 10 with its own forecast is rated like any covered night, from the same samples as Home": selected night 21 Oct against today 11 Oct; tag `Excellent`, no note; `skySamplesResultProvider` (Home) and `skySamplesResultFamily(frame)` return the same sample set and its `nightStart` is the 21st.
- "plus 10 beyond the retained forecast keeps its clear-sky tag with Clouds not included, never today's clouds": today's forecast is 95 percent cloud and does not appear on the plus 10 night (`Excellent` with note `Clouds not included`, never `Too cloudy`).
- "a change of night shows no earlier tag in the same frame, and the new night is its own answer" and "a change of place shows no earlier tag in the same frame": the first read after the move is `Checking visibility` (quiet), not the earlier `Excellent`.

Mutation checks (production reverted after each, `git status` clean): turning the polar words into "stays up" failed both polar tests that read the pill; letting the verdict read keep the previous value on reload (`skipLoadingOnReload: true`) failed both same-frame tests. Removing only the `snapshot.key != skyKey` guard did not fail any test: a second layer (Riverpod's reload to loading) gives the same first-frame pending, so that one guard is not independently pinned.

## 4. Narrow width and 200 percent text (Task 2, OPEN-10: 320 wide)

Existing: CS "at 320 wide with 200 percent text the field, rows, long names and choices wrap and overflow nothing" (search results, verdict slot overridden to none); OD "at 200% text on a phone-width screen the cells, the pill and Retry reflow without overflow" (390 wide); OD "on a narrow screen the card keeps its verdict, reason and one pill inside the column" (320, scale 1); OD "at 320 wide and 200% text the identity page reflows without overflow" (a satellite page).

Gap found and closed (NEW): "a long name and the verdict at the end wrap inside 320 wide at 200 percent text, every line drawn" (list row with the verdict slot) and "the title, the guidance card and the rise and set cells wrap inside 320 wide at 200 percent text" (object page: long title, rated card with a long note pill, times in both cells, nothing scrolls sideways). Both pass with no production change.

### Defect observed, not fixed (owner decision needed)

On the Objects screen at 320 wide and 200 percent text, the one-status bodies (`No connection`, `Couldn't search right now`, `No results found`) are centred in the space between the pinned field and the nav bar. At some viewport heights that space is smaller than the status's own height: a probe at 320 wide, 200 percent, gave an overflow of the status column at height 700 and none at 568, 844, 1000 and 1200 (the result is not monotonic because at 568 the free space is zero or negative). Release builds do not draw the stripe; the text is drawn over the nav bar edge. The fix would change `_inView` in `catalog_screen.dart`, an owner-finished screen, so it was not made. The new 200 percent test therefore uses a 2400-high viewport like every earlier 200 percent test in this area.

Observation, not a defect: on a 320-wide list row at normal text a long "Rises 10:44 · Sets 22:14" wraps before `22:14`; nothing is clipped (`astr-19-25-objects-data-narrow-red.png`).

## 5. Looking at the screens (Matrix C and D)

Running app: the full app would call the production Worker (forbidden here), so the real `CatalogScreen` and `ObjectDetailScreen` were drawn from fixtures by a temporary entry point outside `lib` (deleted, never committed), on the iPhone 17 Pro simulator selected by UDID `AFE4A784-B300-4835-9042-C6F733A02EE2` (two simulators share the name), launched with `flutter run`, one launch per scene. Red Mode there is the app's own `RedModeOverlay` widget wrapped around the screen as in `lib/my_app.dart`, not the Settings switch. There is no nav bar in the fixture. Not looked at in the running app: the object page below its first screen (the cells, the graph), the narrow width, the state screens, the Settings switch, the keyboard, a device.

Native simulator captures (402 wide, 1206 x 2622):

- `astr-19-25-objects-data-phone-sim.png`, `astr-19-25-objects-data-phone-sim-red.png`
- `astr-19-25-detail-data-phone-sim.png`, `astr-19-25-detail-data-phone-sim-red.png`

Seen: Objects reads as the Phase 18 look (title Celestial Objects / Explore the cosmos, field, category tabs with the last tab clipped by the horizontal scroller, row cards with picture, rise and set line and a verdict pill at the end: Excellent, Good, Fair, Poor, Too cloudy, Not visible). Under Red Mode every pill still reads by its word. The object page top shows the centred identity, family tag, Family and Brightness cards with the Excellent pill in the Brightness head, the Show on Sky Map button, the guidance card, then Position now.

Widget-rendered captures (labelled widget-rendered: real fonts, fake sources, drawn through a `RepaintBoundary` inside `tester.runAsync`; not a device and not the running app), phone width 390, narrow width 320, each plain and under Red Mode (`-phone`, `-phone-red`, `-narrow`, `-narrow-red`). Written by `ASTR_CAPTURE_DIR=... flutter test ... --plain-name "evidence captures"`:

- Objects: `astr-19-25-objects-{data,loading,error,empty,no-results,offline,unavailable}-<width>[-red].png`
- Detail: `astr-19-25-detail-{data,loading,stale,error,polar}-<width>[-red].png`

Looked at (and found as intended): objects-data-phone, objects-data-narrow-red, objects-offline-narrow, objects-error-phone-red, detail-polar-narrow-red, detail-error-narrow, detail-stale-phone-red, plus the native captures above. Offline reads `No connection` in plain words; the error reads `Objects unavailable` with its reason under an exclamation mark; the polar page reads `--:--` in RISES and SETS with one pill `Mars stays below the horizon all day`; the error page reads `--:--` with one pill `Rise and set times unavailable today` and the single small retry tile; the stale page keeps the verdict and says `Cloud forecast saved 3 h ago · Clouds may have changed` in one pill. Every state is readable by its words under Red Mode. Not individually opened (generated by the same code): the other 36 captures. The Visibility graph in the captures is the fixture's flat line and a `Cloud forecast unavailable` caption from the fixture, not a result to judge.

The PNG files are gitignored in this folder and exist locally only.

Defects against the Phase 18 amendments: none found. The one layout defect in section 4 is reported to the owner.

## 6. Commands and results

| Command | Result |
|---|---|
| `flutter analyze lib/features/catalog/presentation` | 25 infos, all pre-existing (none in a file this plan touched); 0 errors |
| `flutter analyze test/features/catalog/presentation/screens/objects_acceptance_states_test.dart` | No issues found |
| `flutter test --no-pub test/features/catalog/presentation` before the plan | 355 passed, 9 skipped |
| same, after Task 1 | 374 passed, 9 skipped |
| same, after Task 3 (captures group added, skipped without `ASTR_CAPTURE_DIR`) | all passed, 8 more skipped |
| `flutter test --no-pub test/features/catalog` | 1515 passed, 17 skipped in three runs; one earlier run reported 4 failures that I did not capture (progress reporter) and could not reproduce in the next three runs |
| whole repository `flutter test --no-pub` | 4298 passed, 38 skipped, 1 failed: `input_recovery_provider_test.dart` "inputRecoveryProvider weather that failed offline recovers by itself when the connection returns" (null check at line 357); it passed alone in four runs, so it is flaky and unrelated to this plan |
| `git show --stat --format= HEAD~1` (Task 1) | one path under test/, none under lib/ |

Checks not run: a physical device, TalkBack, VoiceOver (Phase 20 and the Phase 17 gates); the Settings Red Mode switch; the narrow width on the simulator; a satellite page (no claim made).
