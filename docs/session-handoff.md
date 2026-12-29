# Session handoff — 2026-10-11

## Phase 19 gap closure — 2026-12-29 (plans 19-36 to 19-41)

The verifier's two gaps (`19-VERIFICATION.md`, gaps_found) were closed in the code by plans 19-36 to 19-40 and checked together by plan 19-41. UX-01, UX-02 and UX-03 are not marked complete here; the phase verifier decides. No owner answer in the GAP2 rows says accept, so `19-VERIFICATION.md` carries no override.

| Plan | What it did |
| --- | --- |
| 19-36 | The retained weather window ends at local noon of day plus 11; the night of plus 10 is rated and pressable; the horizon counts from the place's civil date (IN-05); WR-02 fixed |
| 19-37 | Owner gate (rows GAP2-3.3, 3.4, 3.6, 3.8A, 3.8B, all the recommended answers); Add location says "No results found" or "Couldn't search right now"; Terms shows the error toast for a failed write; Splash unchanged |
| 19-38 | No Retry for air-quality hours the request can never return (plus 6 and later); the late hours of plus 4 keep theirs |
| 19-39 | A failed read of the saved places is an error on Locations and in the sheet; the Objects one-status body scrolls instead of overflowing |
| 19-40 | The rise and set cells stand two by two and the VISIBILITY and MOON cards stack when a narrow phone or larger text leaves no room for whole words, on the website first and then in the app |
| 19-41 | Final-tree checks, the look at the running app, and these ledgers |

**Final-tree run (plan 19-41, real results in `.planning/ui-reviews/phase-19/astr-19-41-evidence.md`).** `flutter test --no-pub`: 4656 passed, 126 skipped, 0 failed, one run (the skip count is 121 less the un-skipped plus 10 test plus six opt-in capture tests added by 19-40). `flutter analyze lib`: 573 findings, 0 errors, 22 warnings, 551 infos; two new infos on one line of 19-39 (`user_locations_provider.dart` line 36). The 22 mirrors are identical, `sync-source --check` matches 145 copies, and the six website commands exit 0 (the HTTP check serves the local build; no production service was called). The flaky tests (`input_recovery_provider_test`, `iss_objects_route_test`, `sky_path_test`) all passed in this run; the orchestrator saw `sky_path_test` fail once in a wave-2 full run and `input_recovery_provider_test` fail in a parallel run of 19-40, each passing alone; neither reproduced, the cause is not found and they stay listed.

**Seen in the running app (iPhone 17 Pro simulator, 402 wide, fake sources, plain and Red Mode).** Forecast rows plus 5 to plus 11 (plus 10 rated and opening Home on that night, plus 11 static with one pill), Atmospherics at plus 6 (note, no Retry) and plus 4 (note and Retry), Add location with no match and a failed search, Terms after a failed write, Locations and the sheet with a failed read, Objects "No connection" at normal and 200 percent text, Home at normal and 150 percent text. 320 wide is plan 19-40's rendered pictures only; nothing here is a device result.

**New or carried findings from plans 19-36 to 19-41 (not decided, not fixed).**

| # | Finding |
| --- | --- |
| 3.25 | Two info-level analyzer findings (`always_specify_types`, `only_throw_errors`) on the `throw` of the read failure in `user_locations_provider.dart` line 36 (19-39) |
| 3.26 | At 320 wide and 200 percent text the conditions card's compact Explore button is clipped at the bottom (fixed 34 high) and "Cloud Cover" wraps; no layout error is reported (19-40, seen in a rendered picture) |
| 3.27 | At 320 wide, 200 percent text and height 700 the "Loading objects" status placed directly in the Objects body overflows by 114 px in the first frames (19-39) |
| 3.28 | Assumption of 19-38: the air-quality hours between the model's real end (about today plus 4) and the end of the requested days keep their Retry, on the reasoning that a later model run can fill them; not shown to hold |

Findings 3.9 to 3.24 below are unchanged and still open.

## Phase 19 acceptance record — 2026-12-29 (plan 19-29)

Phase 19 is executed and awaits the phase verifier. **UX-01, UX-02 and UX-03 are not marked complete in this record**; the verifier decides. Nothing below claims a device result: no physical Android or iOS device ran any of it. Screens were seen only in test-engine renders and, for some plans, on the iPhone 17 Pro simulator from fixtures.

**What changed.**

| Area | Result |
| --- | --- |
| Observing nights | One night range for every reader (19-01); the prediction range is today plus or minus 10 days (19-05); the night is a place plus a frame date and Home is its selected member (19-10, 19-13 adds the astronomical state of a night: the sky model with cloud left out, never worded as clear). |
| Coverage ends | Earth rotation to 2027-05-20 by a stated bound (19-09, owner EPH-MECHANISM); time scale to 2027-07-01 (no IERS Bulletin C newer than 72); derived from the constants (19-31); narrative documents reconciled (19-32). |
| Event engine | Moon phases, seasons, oppositions, greatest elongations, conjunctions, lunar and solar eclipses, with their rules and references (19-07, 19-11, 19-14, 19-17, 19-20, 19-21, 19-34); the shared geometry and scan helper (19-30). Meteor showers are built and not offered (19-22, 19-35). |
| Screens | Events of today on Home (19-16) and Upcoming events on Forecast (19-23), with a map control and a not-supported toast (19-18); Forecast day rows on the night-keyed state (19-12, 19-19); the star rating, `ForecastLogic`, the highlights stack and the qualitative condition service deleted after zero-caller checks (19-16, 19-19). |
| Acceptance | State matrices, narrow-width and large-text checks and simulator captures for Home, graphs and Atmospherics (19-24), Objects and detail (19-25), Forecast (19-26), Settings, Locations and Add location (19-27), Splash and Terms (19-28). Evidence: `.planning/ui-reviews/phase-19/astr-19-NN-evidence.md`. |
| Website | Component and science pages reconciled with the finished phase (19-33); `docs/celestial-events.md` carries the final status table. |

**Verification run on 2026-12-29 (real results; the commands and output are in `.planning/ui-reviews/phase-19/astr-19-29-evidence.md`).**

| Check | Result |
| --- | --- |
| `flutter test --no-pub` (whole suite) | All passed: 4555 passed, 121 skipped, 0 failed (one run) |
| `flutter analyze` (whole repository) | exit 1: 6293 findings, of which 4458 errors, all under `website/` (mostly the app mirror in `website/content/source`, analysed out of context: 4454) or `archive/` (4); 0 errors in `lib`, `test` and `scripts`; not a useful baseline |
| `flutter analyze lib` | exit 1: 572 findings, 0 errors, 22 warnings, 550 infos. The 2026-12-21 record above was 516 findings, 21 warnings. `git blame` of every finding: none is on a line a Phase 19 commit wrote |
| `flutter analyze` of `test` | 966 findings, 0 errors, 17 warnings; 24 are info-level style lints on lines Phase 19 plans wrote (`astr_context_test`, `night_keyed_inputs_test`, `locations_states_test`, `splash_terms_states_test`); none is a warning |
| Token guard over `lib/features`, `lib/app`, `lib/main.dart`, `lib/my_app.dart` | one hit: `lib/features/sky_map/sky_map_screen.dart` line 1624, `fontWeight: FontWeight.bold` (open, OQ-11) |
| Mirrors | the 22 `website/content/flutter/astr_*.dart` files are byte-identical to `lib/core/design` |
| Event validators | `validate_events_astronomical`, `validate_events_geometry`, `validate_events_eclipse`: all exit 0, differences inside their limits |
| Website `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `sync-source --check` | no error from any; `tsc`, `check` and `sync-source --check` exit 0 with the status captured; the exit status of `lint` and the two builds was not captured (output only, no error); `npm run check -- --http prod` was **not run** (it requests the production site) |
| Three-port visibility and sky checks | **not run**: no scorer or model changed |

**Open gates and findings (none is decided; none is silently dropped).**

| Item | State |
| --- | --- |
| D-03-SOURCE meteor showers | not cleared by the owner; no table ships; engine ready on a synthetic table |
| D-18 event types (Algol minima, Moon apogee and perigee, Moon greatest declination, planet retrograde starts, Earth perihelion and aphelion) | owner: report-only, not built |
| OQ-10 Tier B legacy code (Meeus `AstroEngine`, `EngineIsolateManager`, unwired `WeatherBackgroundSyncService`, `WeatherCachePruningService`, `LocationPrefetchService`, `getDailyForecast` with `DailyWeatherData`) | owner: report-only; not deleted; any deletion is a separate quick task the owner asks for |
| OQ-11 the Sky Map font weight at `sky_map_screen.dart` line 1624 | owner: report-only; unchanged |
| Legacy `DarknessCalculator` and `PrimeViewCalculator` | still feed the Atmospherics DARKNESS readout and Prime View; no aerosol or natural term; Phase 19 did not replace them |
| F1: the +10 night (finding 3.1, WR-02, IN-05) | **Closed by plan 19-36 (2026-12-29).** The retained weather window ends at local noon of day +11, so +10 is rated and its Forecast row opens Home; the plus 11 row stays static with one pill. `.planning/WINDOWS.md` 36 is fixed |
| F2 (finding 3.2) | **Closed by plan 19-38.** A missing air-quality hour at or after the end of the requested days (today plus 4) is a failure without Retry, with the same words; the late hours of +4 keep their Retry (a flagged assumption of 19-38). `.planning/WINDOWS.md` 37 is fixed |
| F3, F4 (findings 3.3 and 3.4) | **Closed by plan 19-40 on the owner's answers GAP2-3.3 (two rows of two) and GAP2-3.4 (stack the cards), 2026-12-29.** The four rise and set cells stand two by two and the card pair stacks when a label or a 144-wide card does not fit; 165 stays the least card height. Seen on the simulator at 402 wide and 150 percent; 320 wide is rendered pictures only. Carried: finding 3.26 below |
| Objects at 320 and 200 percent (finding 3.5) | **Closed by plan 19-39** for the one status and the spinner (the body scrolls, nav-bar room as padding). Carried: finding 3.27 below, the "Loading objects" body at 320 wide, 200 percent and height 700 |
| Add location (findings 3.6 and 3.7) | **Closed by plan 19-37 (GAP2-3.6) and plan 19-39.** A search with no match says "No results found" and a failed search says "Couldn't search right now" (Objects' sentences), manual entry stays offered; a failed read of the saved places says "Locations unavailable" and the sheet says "Saved locations unavailable" |
| Terms and Splash (finding 3.8) | **Closed by plan 19-37 (GAP2-3.8A and 3.8B).** A failed write of the answer shows the error toast "Couldn’t save your answer. Try again." and consent stays not given; Splash keeps naming only the running step and the Splash row of the UI contract is corrected to n/a |
| Red Mode | the dimmer controls (the filled `AstrGlassButton` and the outline button) are hard to read |
| Upcoming events rows | the day-offset words repeat the date column |
| Map button on rows | Moon phase, equinox and solstice rows carry one (19-18); the owner may not want it |
| ISS pass list and disclosure row | built, drawn by no screen |
| Sun minimum altitude for solar eclipses | reuses the 5 degree lunar constant; the owner never confirmed it (19-34) |
| Rotation coverage | ends 2027-05-20 as a stated bound; IERS Bulletin C 73 is expected about January 2027, when `LeapSeconds.verifiedUntil`, its ledger and tests move together |
| Weather payload | about four times larger (516 hourly rows per retained place, 517 across the end of summer time); cache and Hive sizes unmeasured on a device |
| Flaky tests | `input_recovery_provider_test`, `iss_objects_route_test` (4 tests) and `sky_path_test` (1 test) each failed once in a full run during Phase 19 and passed alone; the full run of 2026-12-29 passed them all. Cause not found |
| `docs/stellarium-map-research.md` line 21 | still says the topocentric window ends 2027-02-27; the file is git-ignored and was not edited |
| Earlier gates | Phase 17 ISS acceptance and the CelesTrak permission stay open (above); the 31 open entries of `.planning/WINDOWS.md` (31 are open in total since entries 36 and 37 were marked fixed on 2026-12-29; neither F1 nor F2 is among them) |

**Phase 20 inputs.** Physical Android and iOS runs of every screen above; a measured frame budget for event scans and for the local solar eclipse calculation (tens of milliseconds per eclipse and site on the macOS Dart VM, synchronous on the calling isolate); the weather payload and Hive entry sizes; the owner's decisions on the open findings that change a screen; narrow-device (320 wide) and large-text (150 and 200 percent) runs; VoiceOver and TalkBack; Red Mode on a device; and the re-dating of the Earth-rotation and time-scale ends when IERS Bulletin C 73 appears.

## Forecast on the night-keyed state — 2026-12-28 (plan 19-19)

The Forecast day rows now read the night's state from the same family Home reads, in Home's words, with the cloud at 22:00 or `--:--` and one pill; a night with usable weather selects its night and opens Home, and any other night is a static row. The star rating, the Moon percentage and the stale 7-Day Outlook subtitle are gone, and the legacy rating path (`ForecastLogic`, the Forecast repository, the qualitative condition service, the dead condition-quality provider, the two condition models and the Bortle converter) was deleted in the same plan after a zero-caller check. The owner's answers OPEN-1, OPEN-7, OQ-1 and OQ-9 (no subtitle, seven rows, tap goes to Home with no mark, no aerosol note, no extra staleness bugs) are in the phase decisions. The runtime contract describes the path: [Forecast](runtime-contracts.md). Older sections below that mention the star rating are dated history.

## Phase 19 coverage ends and weather range — 2026-12-28 (plans 19-05, 19-09, 19-32)

**Earth rotation and time scale.** The Earth-rotation end moved from 2027-02-27 to 2027-05-20 UTC (end excluded) by a stated bound, not by a new comparison against a kernel: until continuous UTC takes effect on that date, |UT1 − UTC| stays below 0.9 s, which limits the hour-angle error to 13.54″ (19.6″ with the height budget). The UTC–TAI end, 2027-07-01, did not move because no IERS Bulletin C newer than number 72 existed on 2026-12-28. The mechanism cannot carry a later end, so the limit reopens on 2027-05-20. Sources, hashes and limits are in [the extension ledger](data/astronomy-phase-19-extension.json). The dated Phase 11 and Phase 16 records below keep the 2027-02-27 end as measured history, including the `until_exclusive` domains in the observing acceptance claims, which describe what was compared on 2026-12-20.

**Weather range.** Weather and aerosol are retained from local midnight of today minus 10 to local noon of day plus 11, the end of the observing frame of day plus 10, with the end excluded (21 nights, plus or minus 10; 516 hourly rows). The weather request asks 11 past and 12 forecast days; the air-quality request asks 11 past and 5 forecast days, at most 400 hours. Aerosol data reaches only about today plus 4 days, so later hours take the default optical depth and the verdict says so. The normative statements are in [the runtime contract](runtime-contracts.md); the earlier plus or minus 2 retention below is history.

## Sky Map paths and observing nights — 2026-12-25

The calendar beside Back opens a night at the selected site. Tap **Showing Future** or **Showing Past** to return to live time. The satellite tile beside constellation art loads the active group. Check a cold restart during the two-hour window. With a matching cached response the layer reopens immediately. Without one it shows the next update time and resumes while visible. Tap a diagonal mark (ISS, Tiangong or Hubble) or a small square (other satellites) to preview a short path directly. The owner approved a provisional ±1 day limit per orbit for map positions only. Check motion and responsiveness of a dense sky on real hardware. Pass lists remain ISS-only.

Open Objects → International Space Station → expand a pass → **Preview on Sky Map**. Tap the path or scrub the altitude curve, choose **Aim phone**, then **Now**. Sky Map also has an opt-in satellite tile and ISS search. See [the runtime contract](runtime-contracts.md#sky-map-runtime). The preview covers one predicted pass. For other Sky Map targets, choose **Show path** from the object sheet or search result. The preview spans local noon to the following noon, with five-minute steps, hourly marks and adjacent-night controls. Check a star, a deep-sky target and a moving body with a real phone, especially across midnight. The Sun is map-only. Check phone pointing and motion on real devices before release. The existing phase acceptance and provisional orbit limits below still apply.

## Phase 17 ISS tracking acceptance — 2026-12-21 (plan 17-10)

**Update, 2026-12-25 (quick task 261225-dq5).** On the owner's waiver ("option 2, turn it on now with a 1 day limit") the app now computes the station's position and passes inside a **provisional** element age of 1 day either side of the epoch, for NORAD 25544 only, and the route says Provisional orbit accuracy and Times are approximate. It is a decision, not a measurement: nothing is qualified, no class limit exists, the preregistered rule of [orbit qualification, section 8](iss-orbit-qualification.md#8-amended-iss-only-criterion-preregistered-2026-12-25) is still pending, the third capture (earliest 2026-12-28T03:41:02Z) is still due, and what happens if that evidence fails is in [section 9](iss-orbit-qualification.md#9-the-owners-provisional-iss-only-limit-2026-12-25). The route now sends the one CelesTrak request when the station is opened. The audit below (2026-12-21) describes the state before this change; where it says the route shows only `--:--`, that is no longer so for the station.

**Phase 17 is NOT accepted and the ISS is NOT launch-ready.** ISS-01 to ISS-04 are not marked complete; acceptance is still OPEN. As audited on 2026-12-21 the app showed the station's Objects route with `--:--`, one pill reading "Orbit accuracy not yet verified", no passes and no orbit details, sent no request to CelesTrak and ran no clock (see the update above for the provisional limit since). Every qualified screen has been seen only under a test-only age window with a made-up element set, and the provisional state only in Flutter test-engine renders.

**What works (checked this run).**

| Check | Result |
| --- | --- |
| `generate_iss_visibility_reference.py --check` (system Python) | 21 signal and orbit cases match; reference cases not recomputed (wheels absent) |
| Same, in the scratch venv of the pinned wheels | ok: references recomputed with CSPICE and ERFA, all match |
| `node website/scripts/check-iss-visibility.mjs` | ok, 21 cases (13 likely, 7 not likely, 1 unknown) |
| `iss_pass_visibility_test.dart` | 39 passed; largest differences 0.011 s, 0.00001 km |
| `orbit_provider_client_test.dart` | 63 passed (fake clocks; says nothing about provider permission) |
| `flutter test test/features/astronomy test/features/catalog test/core/engine` | 1172 passed, 0 failed |
| `sync-source.mjs` and `--check` | ok, 130 copies match |
| Website `tsc`, `lint`, `build`, `build:turbo`, `check` (serialised, no site dev server running) | all exit 0 |
| `flutter analyze lib` | **exit 1**: 516 findings, 0 errors, 21 warnings, none on a line Phase 17 wrote (blame checked on the two Phase 17-touched files) |
| `npm run check -- --http prod` | **Not run**: it requests the production site (no production request this run) |

**What blocks acceptance.**

| Gate | State |
| --- | --- |
| D-01/D-02 element-age limit | Open. 17-07 halted at the 2026-12-21 audit; since 2026-12-25 a provisional 1 day limit for the station is enabled by the owner's waiver. It is not qualified: the preregistered rule is pending and the captures are still due |
| D-04 retry after 500 or 503 | Open, **keep-stopped recorded**. CelesTrak's policy asks that a person investigate each refusal and allows nothing within 15 minutes; a 24-hour unattended retry has no written permission. Nothing was sent or requested |
| Height evidence | 30 m largest difference at seven sites against 100 m. A check, not a bound; cliffs and elevated observers are not covered |
| Device, VoiceOver, TalkBack, real Red Mode, reduced motion | **Not run.** No device or simulator. Only Flutter test-engine renders and a semantics tree dump were reviewed |
| Visibility never compared with a sighting | Open |
| Human review of the route's wording and layout, 17-08 choices (cloud basis, cadence, 6 hour roll) | Not done |

**Visual review (test-engine renders, not a device; icon glyphs draw as boxes).** The real `ObjectDetailScreen` at 390 and 1200 wide, shipped and test-window states, one pass open, other passes shown, 150 percent text, 320 wide at 200 percent, and the `RedModeOverlay`. No overflow was seen. Findings: at 320 wide and 200 percent text the title breaks inside words ("Inter / natio / nal"); the shared fallback art for the station is the Sun picture, with a generic Satellite pill and `Distance N/A` (pre-existing, logged); under Red Mode the outline "Show all passes" is dim. The website sky page was captured at 500 and 1440 wide (no horizontal overflow, no console error). Semantics tree: headers, spoken values ("14 degrees", "east-south-east"), expanded-state buttons, one live region ("Brightness unknown"); not a screen-reader session.

**How to resume.**

1. Do the manual captures of [orbit qualification, section 5](iss-orbit-qualification.md#5-captures-and-due-dates), starting with the third (earliest 2026-12-28T03:41:02Z), then run `compare --report`. If the evidence blocks the 1 day window, narrow or remove the provisional limit (section 9.6); the owner decides D-02.
2. Only with a recorded pass and the owner's ISS-only authorisation, run 17-07 Task 3, re-summarise 17-07, then re-verify 17-08 to 17-10.
3. Obtain CelesTrak's written clarification or write down an owner-approved reading of the policy ([provider contracts](orbit-provider-contracts.md#recovery-after-a-refusal-d-04-test-injection-only)); only then change the provider composition.
4. Run the station's route on a device: VoiceOver, TalkBack, Red Mode, reduced motion, 200 percent text on a narrow phone.
5. Run `npm run check -- --http prod` when a production request is allowed.
6. Clear or accept the 516 `flutter analyze lib` findings so the plan's command can exit 0.

## Phase 16 observing acceptance — 2026-12-20 (plan 16-08)

**CAT-07 is open.** `python3 scripts/ephemeris/check_observing_family_acceptance.py --check` reads the evidence map at the end of this section, exits 1 while any family is blocked, and prints each reason. `--self-test` shows that a complete made-up set passes and that known gaps are refused. The audit checks what was recorded, the pinned files, the input ledger, the source matrix, `NOTICE` and the product's satellite age limits. It does not run the reference tests.

| Family | State today | What blocks it |
| --- | --- | --- |
| Stars, deep-sky, planets | Supported | — |
| Asteroid, comet, near-parabolic, hyperbolic | Supported | — |
| Moons of other planets (listed, position declared unsupported) | Supported | — |
| Artificial satellites, near-Earth and deep-space | Blocked, deferred by the owner | No element-age limit or calibration. A limit needs precise orbit files that are not acquired, and no source of precise low orbits is confirmed |

**Evidence, by kind.**

| Kind | Where | What it does not show |
| --- | --- | --- |
| Science (model agreement) | [Fixed sky](fixed-sky-qualification.md), [small bodies](small-body-qualification.md), [satellites](satellite-qualification.md), [Phase 11 positions](data/astronomy-phase-11-qualification.json) | Where an object is in the sky |
| Runtime (fake transports) | `orbit_provider_client_test.dart`, `catalogue_orbit_integration_test.dart` | Behaviour against a live provider |
| Native live (one macOS run) | The table below, `orbit_provider_native_smoke_test.dart` | A live comet or deep-space satellite answer, an empty answer, a phone |
| Source | [Input ledger](observing-reference-inputs.md), [provider contracts](orbit-provider-contracts.md), [source matrix](data/catalogue-source-matrix.json) | Permission for another live call |
| Examples | [Vectors](data/observing-family-vectors.json), the Planets and the sky page | A computed satellite pass: none is shown |

**Local-only reference commands.** They need `data/reference-cache/` (git-ignored) and make no request:

```sh
python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger
dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json
flutter test --no-pub test/features/astronomy/data test/features/catalog/data/services/small_body_observing_test.dart test/features/catalog/data/services/satellite_observing_test.dart
```

**Approvals not settled.**

- Settled on 2026-12-20: one native smoke test from this Mac, at most one SBDB request and two CelesTrak requests, was approved. It covers no other object, device, run or retry.
- Not asked yet, because nothing is acquired: the IGS and ILRS orbit files (local comparison is already eligible in the ledger). Later CelesTrak element snapshots are already approved (decision D).

**Native live smoke test, 2026-12-20 06:29 UTC (Task 3).** macOS 27.2.1 desktop, debug test build, Flutter 3.35.1, Xcode 27.2, the app's own provider clients. Run once, passed. Two provider requests were sent.

| Provider | Outcome | Requests | Policy record |
| --- | --- | --- | --- |
| JPL SBDB | Solution found, identity bound, retained, reopened from storage, position computed | 1 lookup | Contact string of decision A, no retry. The reopen sent nothing |
| CelesTrak | Element set found, identity bound, retained, reopened from storage, position refused (`orbitAgeUnqualified`) | 1 element request, no catalogue request | CSV, no retry, no stop. The stored record holds one element request |

The two lookups gave two identities and wrote no Recents entry until the test visited them. No identifier, payload or contact value is recorded here. The test build was then rebuilt without the private values, and the define file was removed.

The project's macOS deployment target (10.15) does not build with Xcode 27.2. The build used `FLUTTER_XCODE_MACOSX_DEPLOYMENT_TARGET=12.0`; no project file changed.

**Checks on 2026-12-20 (Task 3).**

| Check | Result |
| --- | --- |
| `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine` | 1,036 passed |
| `flutter analyze` on the catalogue and astronomy features, the engine, their tests and `integration_test` | Exit 1: no errors, 16 warnings, 235 infos. This plan changed no Dart file |
| `validate_phase11_topocentric.dart` | Passed; largest difference 9.99″ (25″ limit for the fallback policy) |
| `catalogue_matrix_check.py --check` and `--check-mdx`, `catalogue_identity_check.py --check`, ledger `--check-ledger` and `--self-test`, audit `--self-test` | All exit 0 |
| `python3 -m unittest scripts/test_catalogue_matrix_check.py scripts/test_catalogue_release.py` | 154 passed, 1 skipped |
| `website/scripts/sync-source.mjs --check`, `check-observing-families.mjs` | Passed; 127 source copies match |
| `tsc --noEmit`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` in `website/` | All exit 0; `build:turbo` keeps its file-tracing warning. The check's Chrome had the Clarity hosts mapped to nothing |

The Dart and website checks ran on a working tree that also holds other uncommitted work in `NOTICE`, `pubspec.yaml`, `catalogue_release_reader.dart` and new icon files.

**Reopened tasks:** none. No newly approved input was admitted, so 16-01 Task 2, 16-02 Task 2, 16-03 Task 2, 16-04 Task 2, 16-06 Task 2 and 16-07 Task 2 were not rerun.

**Unrun:** the full Flutter suite; a phone, release build or web smoke test; visual review (no website file or rendered surface changed). **Not established:** the CelesTrak empty-answer texts, a live comet answer, and the providers' limits for many devices behind one address.

**Gates on 2026-12-20, before any live request (Task 2).**

| Gate | State |
| --- | --- |
| Native live call to SBDB and to CelesTrak | Cleared: approved 2026-12-20, one smoke test |
| Horizons and SBDB as local references, SGP4 port and vectors, moon names, live-only runtime use | Already satisfied (approvals A to E, 2026-12-19) |
| Satellite element-age limit: matched orbit windows, a low-orbit source, a WGS84 height source | Blocked: not acquired, and not covered by this approval |
| `NOTICE` credits (AIAA 2006-6753, NASA/JPL Solar System Dynamics) | Blocked then: `NOTICE` held other uncommitted work. Added later the same day (below) |

No correspondence was sent.

**Two verification gaps closed, 2026-12-20.** The owner chose to add the missing credits, committing only these lines, to adopt OpenNGC positions, and to defer satellites. Satellite behaviour is unchanged and CAT-07 stays open.

| Gap | Change |
| --- | --- |
| Source credits | `NOTICE` now credits NASA/JPL Solar System Dynamics (no endorsement implied) and cites AIAA 2006-6753 |
| Deep-sky source | The M31, M42 and M45 centres are OpenNGC v20260501 positions (CC BY-SA 4.0, credited in `NOTICE`). They moved by 13″, 35″ and 6.6′ ([record](fixed-sky-qualification.md#deep-sky-centres)). The audit now requires the OpenNGC gate and credit for this family |

| Check after the change | Result |
| --- | --- |
| `flutter test --no-pub` (full) | 2,997 passed, 12 skipped, 0 failed |
| `flutter analyze` on the three changed Dart files | One info on an unchanged line; no warning or error |
| SOFA comparison with the new records, generated twice | Byte-identical; at most 0.029″ over 304 positions, 0.033 s over 44 crossings |
| Audit `--self-test` and `--check` | Pass; exit 1 with 8 families supported and the 2 satellite families blocked |
| Ledger, source matrix and identity checks; `sync-source.mjs --check` | Passed; 127 source copies match |
| `tsc --noEmit`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` in `website/` | All exit 0, with the Clarity hosts mapped to nothing; changed pages reviewed at 1440 and 500 wide |

Not run: a phone, a release build, and any comparison of the new centres against an observation.

**Limits that do not block the audit.** The constellation directions have no recorded source. Many comets read unsupported because JPL's element epoch is more than 365 days old.

<!-- observing-acceptance:json:begin -->
```json
{
  "schema": 1,
  "claims": [
    {"family": "star", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27"},
     "calibration": {"limit": 0.1, "measured": 0.029, "unit": "arcsec"},
     "reference": {"inputs": "real", "command": "flutter test test/features/astronomy/data/fixed_sky_observing_test.dart",
       "test": "test/features/astronomy/data/fixed_sky_observing_test.dart", "record": "docs/fixed-sky-qualification.md",
       "files": {"test/fixtures/ephemeris/fixed_sky_sofa_reference.json": "5e8dacb845f5da533d4fed3ae1adbe0fe97aa9ce2d50aa0e7d3dbaa40028173e"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "deep-sky", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27"},
     "calibration": {"limit": 0.1, "measured": 0.029, "unit": "arcsec"},
     "reference": {"inputs": "real", "command": "flutter test test/features/astronomy/data/fixed_sky_observing_test.dart",
       "test": "test/features/astronomy/data/fixed_sky_observing_test.dart", "record": "docs/fixed-sky-qualification.md",
       "files": {"test/fixtures/ephemeris/fixed_sky_sofa_reference.json": "5e8dacb845f5da533d4fed3ae1adbe0fe97aa9ce2d50aa0e7d3dbaa40028173e"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "planet", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27"},
     "calibration": {"limit": 25.0, "measured": 9.99, "unit": "arcsec"},
     "reference": {"inputs": "real", "command": "dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json",
       "test": "scripts/ephemeris/validate_phase11_topocentric.dart", "record": "docs/data/astronomy-phase-11-qualification.json",
       "files": {"test/fixtures/ephemeris/phase11_topocentric_reference.json": "ace473dc8e270759c9d5ca4146dbd3c195337c3cd34c211c68589497d648fca1"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "natural-satellite", "basis": "model-agreement",
     "domain": {"snapshot": "2026-12-19"},
     "reference": {"command": "flutter test test/features/catalog/domain/identity/natural_satellite_observing_test.dart",
       "test": "test/features/catalog/domain/identity/natural_satellite_observing_test.dart", "record": "docs/observing-reference-inputs.md",
       "files": {"docs/data/natural-satellite-directory.json": "c7510bca150a4daa1af4ea0f23ac2ae1b62ec3905e8ab87efe08d07f0c5dc68f"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "asteroid", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": 365},
     "calibration": {"limit": 0.25, "measured": 0.025, "unit": "degree"},
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/small_body_observing_test.dart",
       "test": "test/features/catalog/data/services/small_body_observing_test.dart", "record": "docs/small-body-qualification.md",
       "files": {"data/reference-cache/small-bodies/dataset.json": "39074fdbf5f990d50985d3c635789bc15ea626f0ce579b840bb692a590efd3a8"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "comet", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": 365},
     "calibration": {"limit": 0.25, "measured": 0.026, "unit": "degree"},
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/small_body_observing_test.dart",
       "test": "test/features/catalog/data/services/small_body_observing_test.dart", "record": "docs/small-body-qualification.md",
       "files": {"data/reference-cache/small-bodies/dataset.json": "39074fdbf5f990d50985d3c635789bc15ea626f0ce579b840bb692a590efd3a8"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "near-parabolic", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": 365},
     "calibration": {"limit": 0.25, "measured": 0.029, "unit": "degree"},
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/small_body_observing_test.dart",
       "test": "test/features/catalog/data/services/small_body_observing_test.dart", "record": "docs/small-body-qualification.md",
       "files": {"data/reference-cache/small-bodies/dataset.json": "39074fdbf5f990d50985d3c635789bc15ea626f0ce579b840bb692a590efd3a8"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "hyperbolic", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": 365},
     "calibration": {"limit": 0.25, "measured": 0.094, "unit": "degree"},
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/small_body_observing_test.dart",
       "test": "test/features/catalog/data/services/small_body_observing_test.dart", "record": "docs/small-body-qualification.md",
       "files": {"data/reference-cache/small-bodies/dataset.json": "39074fdbf5f990d50985d3c635789bc15ea626f0ce579b840bb692a590efd3a8"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "satellite-near-earth", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": null},
     "calibration": null,
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/satellite_observing_test.dart",
       "test": "test/features/catalog/data/services/satellite_observing_test.dart", "record": "docs/satellite-qualification.md",
       "files": {"test/fixtures/ephemeris/satellite_pass_reference.json": "6ceff6266a77442770e7b5468bdd3ea4c3621896246e1db83ff4af59b56e2254", "test/fixtures/ephemeris/sgp4/tforverf.out": "cbe6f3ed115de11e0fe0a803910a3f99d41ccf2bb678881836b1cb5fee1efec7"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}},
    {"family": "satellite-deep-space", "basis": "model-agreement",
     "domain": {"from": "2000-01-01", "until_exclusive": "2027-02-27", "element_window_days": null},
     "calibration": null,
     "reference": {"inputs": "real", "command": "flutter test test/features/catalog/data/services/satellite_observing_test.dart",
       "test": "test/features/catalog/data/services/satellite_observing_test.dart", "record": "docs/satellite-qualification.md",
       "files": {"test/fixtures/ephemeris/satellite_pass_reference.json": "6ceff6266a77442770e7b5468bdd3ea4c3621896246e1db83ff4af59b56e2254", "test/fixtures/ephemeris/sgp4/tforverf.out": "cbe6f3ed115de11e0fe0a803910a3f99d41ccf2bb678881836b1cb5fee1efec7"},
       "run": {"date": "2026-12-20", "outcome": "passed"}}}
  ],
  "native_smoke": [
    {"provider": "sbdb", "approval": {"status": "approved", "date": "2026-12-20"},
     "run": {"kind": "native-live", "outcome": "passed", "date": "2026-12-20",
       "environment": "macOS 27.2.1 desktop, debug test build, Flutter 3.35.1",
       "policy": "one lookup, approved contact string, no retry"}},
    {"provider": "celestrak", "approval": {"status": "approved", "date": "2026-12-20"},
     "run": {"kind": "native-live", "outcome": "passed", "date": "2026-12-20",
       "environment": "macOS 27.2.1 desktop, debug test build, Flutter 3.35.1",
       "policy": "one CSV element request, no catalogue request, no stop, no retry"}}
  ]
}
```
<!-- observing-acceptance:json:end -->

## Phase 15 catalogue release and owned-cache evidence

The catalogue lookup page now demonstrates the offline, prior stale release, interrupted and
unverified update, client incompatibility, low space, missing coverage, confirmed absence,
retained detail and evicted detail outcomes using the shared feedback components. A temporary
fake bucket and the app's installed-release reader drive the Flutter examples. The example tests
also exercise typed installer refusals, a bounded candidate, Hive retention and eviction, and a
complete synthetic source whose verified miss is a confirmed absence.

| Check | Recorded result |
| --- | --- |
| `python3 -m unittest scripts/test_catalogue_release.py` | 128 passed, one skipped because the OpenNGC pins could not be checked against unstaged inputs |
| `flutter test --no-pub test/features/catalog test/app test/core/engine/database` | 611 passed |
| `flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart` | 10 passed, including each recovery state |
| `flutter analyze lib/features/catalog test/features/catalog` | Exited 1. The final broad analysis found one existing warning, 119 existing infos and zero errors. Every diagnosed file matched its pre-plan version. Targeted analysis of the Dart example and widget test reported zero issues |
| `python3 scripts/catalogue_matrix_check.py --check-mdx` and `node website/scripts/sync-source.mjs --check` | Passed. The page tables match the matrix and all 121 source copies match their originals |
| `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` from `website/` | Passed |
| `npm run check -- --http prod` and `npm run check:catalogue` from `website/` | Passed. All expected pages and the icon returned 200 with clean Chrome and server logs. Python contracts passed and Dart matched the 27 shared reads |
| Chrome walkthrough | All ten outcomes rendered at 1440 × 960 and 390 × 960, including doubled playground text at 390 px. Offline Retry entered Loading then restored the same provenance, and the six-row recovery table rendered correctly |

Task 1 screenshots start with `astr-15-07-tracer-` and Task 2 screenshots with
`astr-15-07-recovery-` under the local `.planning/ui-reviews/phase-15/` evidence directory.
The review contact sheet and three `astr-15-07-diff-` captures show the recovery choices and
the table added around the original card. The narrow site-wide Support control can overlap
the article below the example.

Real inputs are tracked independently. The pinned OpenNGC pair was absent. G3 remains narrowed,
with the bright-star selection, CSV and approved pin pending. No lawfully supplied sample was
identified for the local-only scale run. The [reproduction guide](catalogue-build-reproduction.md)
records the required pins, commands and input gates. D0 stays open with the bucket gate partial.
The production domain, kill switch, phone measurements and release qualification remain pending.

## Sky Map and navigation baseline — 2026-12-08

The owner brought Sky Map into the current app. The centre action opens it full screen above the four-tab shell, and Back restores the previous tab. Once an observing site is available, the map opens on Ursa Major and prompts the user to raise the phone to follow the sky. Empty sky taps toggle the controls. Search sits inside the rotating compass ring and selecting a result guides the user toward it. Object details preserve local information when Wikipedia trivia is unavailable. See the [Sky Map implementation](catalogue-spec.md#13-interactive-sky-map) and the [navigation component](../website/content/components/nav-bar.mdx).

The current UI baseline includes Tabler icons, the revised navigation margins, and a Current location option in the shared location picker. The map bundles the owner's blue constellation art adaptations with credit to Johan Meuris and Stellarium. Keep the packaged attribution and in-app credits with future artwork updates. [Location sheet](../website/content/components/sheet.mdx) · [Sky Map asset credits](../assets/sky_map/README.md)

On 2026-12-08, `flutter test --no-pub test/features/sky_map test/navigation/navigation_test.dart --reporter expanded` passed 21 tests. The run covered simulated motion continuity, target search and recents, offline Gaia tile reuse, texture alignment, local details when Wikipedia fails, and navigation. Physical-device qualification, live provider checks, release builds, and website builds were outside this documentation pass. Phases 20 and 21 still own device qualification and release evidence.

## Phase 12 catalogue contracts and source gates - 2026-12-07 (plans 12-01 to 12-15)

Plan 12-15 ran the whole Phase 12 evidence chain once and recorded what each command printed. It changed documentation only, no app code. Every result below comes from a command run on 2026-12-07 at commit `9245e5b`, with no network request and no call to any production Worker, D1 or R2 endpoint. A check that did not run is listed under Not run, never as passed. The owner gates are summarised further down: device measurements, the bucket gate, the provider requests and the bright-star file are all still open.

| Check | Result |
| --- | --- |
| `catalogue_matrix_check.py --check` | Exit 0: `ok   catalogue source matrix and rendered docs agree` (includes the forbidden-claims scan) |
| `catalogue_matrix_check.py --check-mdx` | Exit 0: `ok   catalogue page tables match the matrix` |
| `catalogue_identity_check.py --check` | Exit 0: `ok   identity vectors` (object IDs, aliases, limits, lookup, capabilities, source records, redirects, identity records) |
| `catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl` | Exit 0: `ok   id ledger (49 lines)` |
| `catalogue_id_ledger.py --check-dart lib/features/catalog/data/legacy/legacy_id_table_data.dart` | Exit 0: `ok   legacy id table data (34 entries)` |
| `catalogue_capacity_check.py --check` | Exit 0: `ok   capacity validator (fixtures)` |
| `catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json` | Exit 0: `ok   budget model (assumed inputs flagged)`. The model rests on assumed inputs and states design-bounded exposure with a kill switch; usage alerts are not a spending cap |
| `catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json --allow-missing` | Exit 0, state **not-measured**: the file does not exist |
| `catalogue_capacity_check.py --bucket-gate docs/data/catalogue-bucket-gate.json` | Exit 0, state **partial**, no problems |
| `catalogue_core_probe.py --check --inputs /tmp/astr-d0` | Exit 0: `ok   prototype core record reproduces`; `bright stars: not included (record); input absent`. The inputs were already staged by the owner on 2026-12-06; this run downloaded nothing |
| `astr_catalogue_paths.py --check` | Exit 0: `ok   Python catalogue contracts and corruption checks` |
| `dart run scripts/astr_catalogue_paths.dart` | Exit 0: `ok   dart passes the shared vectors (27 reads)` |
| `flutter test --no-pub test/features/catalog test/app test/core/engine/database` | Exit 0: **464 passed, 0 failed**, `All tests passed!` |
| `flutter test` (full suite) | Exit 0: **1,940 passed, 12 skipped, 0 failed**. The Phase 11 baseline was 1,696 passed and 12 skipped: 244 more passed, the same 12 skipped, no previously passing test fails |
| `flutter analyze lib/features/catalog lib/app/router/app_router.dart test/features/catalog integration_test test_driver scripts` | Exit 1 on infos and warnings: **94 issues, 0 errors, 2 warnings, 92 infos**. **0** are in a file Phase 12 created. 7 infos are in `lib/app/router/app_router.dart` (`always_specify_types`), a file Phase 12 changed in two lines (one import, the `objectId` line); none sits on a changed line. The other 87 are in files Phase 12 did not touch (for example `scripts/generate_city_db.dart`, `scripts/astr_catalogue_paths.dart` and older catalogue tests). A bare repository analyze was not run, because it fails on the mirrored website sources and `archive/` |
| `node website/scripts/sync-source.mjs --check` | Exit 0: `ok   97 source copies match the repository` |
| Website chain (`tsc`, lint, webpack build, Turbopack build, `check`, `check -- --http prod`) | Recorded by plan 12-14 at `9245e5b` as all passed; **not rerun here**, because no website or mirrored file changed since (HEAD is that commit, `git status` is clean for `website/`, and the source-copy check above passes) |
| Commit hygiene (`git log --name-only` over the 48 commits `b16e365..9245e5b`, then `git diff --cached --name-only`) | No path under `.planning/` and no root `CLAUDE.md` in any commit; no commit mixes `website/` paths with app paths; nothing was staged before this plan's own staging |

**Gates.** The states below are quoted from `docs/data/catalogue-source-matrix.json` and the validators above. No gate is closed, and the D0 release gate remains open.

| Gate | State | What remains owner-gated |
| --- | --- | --- |
| G1 source rights | **open** | The rights register is complete for 17 sources: 9 have a request drafted and unsent, 8 need none. The owner reviews and sends the drafts in `docs/catalogue-source-questions.md`, then records each reply |
| G2 deep-source completeness | **narrowed** | PGC2003, 2MASS XSC and deeper-survey exports need their rights replies first, then bounded samples. Live route coverage is not demonstrated |
| G3 final source selection | **narrowed** | OpenNGC v20260501 is pinned by SHA-256 and Hipparcos I/239 is chosen for measurement. The owner confirms the bright-star choice (AT-HYG stays a candidate) and selects a constellation source with a stated licence |
| G4 lookup proof | **open** | The alias prototype is a laptop measurement. A real alias fan-out, fuzzy recall and a block layout need an approved real table, then the named-device runs |
| G5 runtime proof | **narrowed** | Bucket gate is partial: O1, O2 and O5 are recorded; O3 (range and cache test on a production domain) and O4 (kill-switch rehearsal) were deferred. No R2 timing and no phone measurement exist |
| G6 core and pack proof | **open** | No installed core has been built or measured on a device. The sizes in the D0 report are proposals, and the prototype core is a desktop artefact outside the repository |

**Owner-gate outcomes, as recorded.**

- **Provider requests (G1).** The owner answered that none were sent. All 9 drafts are unsent; nothing was sent to any provider, and no reply exists.
- **Device measurements (D-05).** Not measured: `docs/data/catalogue-device-measurements.json` does not exist, and no emulator or desktop figure was substituted. The owner named three phones (Galaxy S24 Ultra, vivo V29e, vivo Y200, all 256 GB UFS; no iPhone and no eMMC phone) as context taken from public product pages. They are not measurements. The on-device probe `integration_test/catalogue_capacity_probe_test.dart` is analysed but was never run on a device.
- **Bucket gate (D-06).** Partial. O1: the `r2.dev` public development URL is disabled and no custom domain is assigned on the `astr-zones` bucket. O2: the last-30-days dashboard cards read 750.57 MB average storage, 4 Class A and 7 Class B operations (the unit of MB is not stated by the dashboard; 10^6 bytes is assumed). O5: two budget alerts are set (10 and 20 USD) and are informational only, not a cap. O3 and O4 are empty.
- **Bright stars.** Not included. The owner supplied no `bright-stars.csv`, so the prototype core holds OpenNGC only and nothing was substituted.
- **Cost.** The budget model uses assumed inputs. It describes design-bounded exposure with a documented kill switch that has not been rehearsed; it is not a guarantee of zero cost, and a kill switch cannot refund charges already billed. The budget lock stays open.

**Success criteria (ROADMAP, Phase 12).**

| Criterion | Evidence |
| --- | --- |
| 1. Every family and search mode has a coverage and rights status; unresolved permissions stay gates | `docs/data/catalogue-source-matrix.json` (17 rights rows, 8 family rows, gates G1 to G6) checked by `scripts/catalogue_matrix_check.py`; the D0 report tables and the page tables on `website/content/catalogue-paths.mdx` are generated from it |
| 2. Device, storage, download and read measurements justify budgets and a zero-cost delivery design; alerts are not a cap | Validators in `scripts/catalogue_capacity_check.py` (fixtures, budget, measurements, bucket gate), `docs/data/catalogue-budget-model.json`, `docs/data/catalogue-bucket-gate.json` and the owner runbook `docs/catalogue-owner-gates.md`. The measurement half is **not met**: device state not-measured, bucket gate partial, budget lock open, so the budgets remain proposals |
| 3. One catalogue contract covers identity, namespaces, aliases, provenance, ambiguity and capabilities; legacy migration preserves user metadata | `lib/features/catalog/domain/identity/` (object ID, namespaced alias, limits, lookup, capability, source record, redirects, identity record), `domain/repositories/i_catalog_lookup.dart`, `data/legacy/` (ID table, seed adapter, route key, `LegacyReferenceMigrator`), `catalog_lookup_provider.dart`, the tests under `test/features/catalog/domain/identity`, `test/features/catalog/data/legacy` and `test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart`, and the genesis ledger `docs/data/catalogue-id-ledger.jsonl` |
| 4. Cleared fixtures and contract documentation agree; prototypes and candidates stay labelled | `docs/data/catalogue-identity-vectors.json` read by both Dart and Python (`catalogue_identity_check.py`, `astr_catalogue_paths.*`), fixture IDs outside the shipped range, the [runtime contract section](runtime-contracts.md), `docs/catalogue-spec.md`, `docs/catalogue-d0-report.md` and the Catalogue lookup page, whose tables are checked against the matrix. The prototype core is labelled desktop and not shipped; AT-HYG and other candidates are not adopted |

**Found.**

- **OpenNGC v20260501.** 14,033 rows, 652 Dup, 10 NonEx, 13,371 objects (13,969 NGC rows and 64 addendum rows). 65,089 distinct alias strings and 65,100 alias and object pairs, at most 3 objects per alias. The prototype core is 3,518,464 bytes (1,003,934 gzipped), content SHA-256 `6e310dc3…`. Timings are desktop, not phone.
- **Bright stars.** `bright_stars.included` is false: "no owner-supplied bright-star file; bright stars not included; nothing substituted". The owner supplies `bright-stars.csv` later if wanted.
- **Genesis ledger.** 49 lines (34 mint, 15 bind), head SHA-256 `909af1b295eef3aea6da0e28182f4a1ebc8129fe52031bc62ff5424cdbac9dcf`. The owner approved the two-scope model on 2026-12-07: 13 Crockford Base32 characters, first character 0 to 3 for hosted objects and 4 to 7 for device-minted ones.
- **3I/ATLAS.** Observed once on 2026-12-06: the prototype normaliser keeps the key `3I/ATLAS` and routes it to name candidates, not small bodies, because its comet pattern does not match. Recorded as a known gap, not asserted, and tracked for Phase 18.
- **Pluto and Polaris.** Through the seed adapter, `pluto` (a dashboard object id the seed does not list) and Polaris (a star only the SQLite file lists) both answer an incomplete not-found, meaning missing coverage and never a confirmed absence.
- **Saved references.** The inventory found no object reference persisted anywhere in the app (Hive boxes, settings, GetStorage keys, the SQLite locations table), so `LegacyReferenceMigrator` is the boundary for the later saved-objects feature.
- **Identity record.** The plan's under-300-byte target is unreachable with its own shape (about 26 bytes of overhead per alias). The 512-byte cap is kept; the measured worst case is 410 bytes.

**Not run.**

- Physical-device measurements of any kind, including the capacity probe on a phone, and so every storage, time and read figure for a phone.
- The Cloudflare steps O3 (range and cache test on a production domain) and O4 (kill-switch rehearsal); no call to a production endpoint was made.
- Sending any provider request; the bright-star file; a constellation source.
- The website chain was not rerun in this plan (see the table). The Catalogue lookup page at 200% root text was **not** viewed; plan 12-14 checked it at 1440 and 500 px only.
- A bare `flutter analyze` of the whole repository, by design.
- Release timing, memory and artifact inspection remain Phase 20. Phase 12 changed no app screen, so no Red Mode, reduced-motion, keyboard or screen-reader check applies to it.

**Pending owner decisions (listed, not decided).**

1. Whether to add a React and TypeScript port of the normaliser or the identity vectors. The recorded default is not applicable, with the shared JSON vectors as the contract.
2. The bright-star source beyond the Hipparcos I/239 measurement (AT-HYG remains a candidate), and whether to supply the optional owner-run `bright-stars.csv`.
3. The identity-record container cap and per-record bound proposals (A4).
4. The budget headroom factors.
5. The optional ESA confirmation (non-gating).
6. Whether to add allowlist lines to `.gitignore` for the new docs and `docs/data` files that were force-added.

Also open from earlier plans: whether `photometry` is the right capability name for the specification's brightness estimate (plan 12-07, owner confirmation), and the sending of the nine drafted requests.

Phase 12 closes without waiting for provider replies, devices or Cloudflare steps. Phases 13 and 14 do not depend on the open gates.

## Phase 11 science acceptance — 2026-12-04 (plan 11-13)

Plan 11-13 checked the active app wiring, the published science and the runtime contract against the pinned references, using real runs. It changed documentation only, not app code. The [acceptance record](astronomy-replacement.md#phase-11-acceptance-record--2026-12-04) and the [operation limits](runtime-contracts.md#phase-11-operation-limits) hold the details. The [Planets and the sky](../website/content/planets-sky.mdx) page publishes the same limits.

| Check | Result |
| --- | --- |
| Regenerating the position and event references (Python 3.14.6, SpiceyPy 8.2.0 / CSPICE N0067, NumPy 2.5.4, PyERFA 2.0.1.5 from wheels matched to PyPI digests; every input kernel and the IERS file matched its pinned SHA-256; `--verify-finals`) | **Both byte-identical** to the committed fixtures (`ace473dc…fca1`, `c00279b0…5a77`) |
| `validate_phase11_topocentric.dart`, `validate_phase11_events.dart` | **Passed**; every figure equals the qualification ledgers (720 position cases; 52 event windows) |
| Typed routes against the fixtures (`jpl_astro_engine_test`, `jpl_observing_ephemeris_test`, `ephemeris_boundary_test`, `horizon_events_test`, `observing_night_logic_test`) | **65 passed** |
| `flutter test` (full suite) | **1,696 passed, 12 skipped, 0 failed** |
| `flutter analyze lib test scripts` | **0 errors, 35 warnings, 1,267 infos** (exit 1 on infos and warnings) |
| `flutter analyze` (whole repository) | **Exit 1: 2,780 errors**, all in `website/content/source/` mirrors (2,778) and `archive/` (2); pre-existing, none in app code |
| No-Swiss check | Boundary test passed; no `sweph`, `swisseph` or `swe_calc` in tracked `lib`, `test`, platform folders, `pubspec.yaml` or `pubspec.lock` |
| Source sync and `--check` | **94 copies match**; the 17 Flutter token mirrors are byte-identical |
| Website: `tsc`, lint, webpack build, Turbopack build, `check`, `check -- --http prod` | **All passed**, run in a scratch copy because the owner's dev server was using `website/.next` |

**Found.** NAIF withdrew the pinned Earth-orientation kernel `earth_000101_270227_261201.bpc` on 2026-12-03, and the Internet Archive has no copy. Reproduction used a locally preserved copy that matches the pinned hash. Support for Earth rotation ended on 27 February 2027, 85 days from then; Phase 19 moved the end to 20 May 2027 by a stated bound (see the Phase 19 section at the top), and after that date every topocentric position, event, night and curve reads Date not supported until a newer qualification ships. NOTICE now records Swiss Ephemeris as removed. The ERFA and Astronomy Engine notices ship in app binaries, but the app's licence screen (`lib/main.dart`) registers only Inter. This must be fixed before a store build.

**Visual evidence.** The new section of Planets and the sky was reviewed at 1440 and 500 px wide, and at 500 px with 200% root text. The section and its table render in both widths. At 200% text, the existing docs header buttons cover the wordmark, which is pre-existing chrome and was not changed. The captures are temporary scratch files and are not durable evidence.

**Not run.** A fresh debug build was installed on the QA iOS simulator. It launched to the OS location prompt, which this session could not answer, so no Home screen evidence was captured. No physical device, Red Mode, reduced-motion, keyboard or screen-reader check was run. No app screen changed in this plan. Release timing, memory and artifact inspection remain Phase 20.

## Phase 10 complete — 2026-12-02

The owner confirmed the simulator checklist passed. Phase 10 is closed. The [reconciliation ledger](phase-10-reconciliation.md#closeout--2026-12-02) records the final test and documentation evidence. The design system now gives the [Night calendar](../website/content/components/night-calendar.mdx) its own component page and records its use in the nav bar, button and sheet docs.

Phase 11, Astronomy Contract Completion, is ready for planning. It owns typed rise/set outcomes, observer/time/frame conventions at the engine boundary and independent reference comparisons. Wider weather coverage and final physical-device qualification remain in Phases 19 and 20.

## Earlier Phase 10 follow-up — 2026-12-02

All 12 plans are built. The Atmospherics graph now fills its plot width, and Home pull-to-refresh keeps a manual place and night. The calendar uses the observing place's date for its bounds. Both recovery dialogs wait behind detail screens, overlapping GPS requests share one device attempt, and deletion feedback reports a return to current location only after a successful device fix.

At this earlier checkpoint, Astr built and launched on the booted iPhone 17 simulator, and the owner kept interactive acceptance open. The owner subsequently confirmed the checklist passed, as recorded above.

The Flutter suite reported 1,514 passed and 12 skipped. The final two test files reran after the last cleanup and all 21 tests passed. Analysis on the changed Flutter files was clean. TypeScript, website lint, both builds, static checks with all 91 source copies, and production HTTP and console checks passed. The conditions graph was inspected in desktop and phone-width browser captures. The browser GPS dialog returned focus to its trigger.

## Update 2026-11-07 (quick task 261107-vnt, fixes for the Phase 10 UAT gaps)

This block supersedes the statements below that it names; the rest of the file is history and is unchanged. The runtime rules are in [runtime contracts](runtime-contracts.md).

- **Startup.** After the usable moment the startup route plays a short brand sequence (logo, ring, wordmark, then a fade of the whole screen), about 1.75 seconds at the earliest, and only then does Home fade in. This is the owner's decision and replaces "the shell opens as soon as the location attempt ends". It never waits for sky data, weather, zones or the warm-up, and a failure never exits. A first-ever launch plays it after Terms.
- **Native launch screen and Lottie.** The native launch screen is now a plain Deep Space 950 (`#000B17`) ground with no mark. `assets/lottie/*`, its asset entry and the `lottie` dependency are removed. The legacy 64 px glyph and the "left in place" statements below no longer hold.
- **Zones.** An absent cell in the zone table is implicit Zone 1 (ratio 0, 22.0 MPSAS); the Worker source answers 200 with `implicit: true` and the client also accepts the deployed Worker's 404 `missing_coverage` for the requested cell. Timeout, offline, 429, 5xx and malformed answers stay unavailable and withhold the verdict. The Worker source change is not deployed.
- **Reconnect and location recovery.** Offline and timeout failures retry quietly on 3, 5, 8, 13, 21 seconds while Astr is in the foreground. A failed place fix opens a required-decision dialog (Try again, Choose location); the location sheet is a saved-place list over Enter location manually and Choose last known Location.

## Current Phase 10 status — 2026-11-02 (after plan 10-11)

Plans 10-01 to 10-11 are built and committed on `feat/reliability-foundation`; plan 10-12 reconciles the documentation and evidence, and verify-work follows. What the app now does, each covered by controlled-clock, widget and unit tests (the evidence and its limits are in [the reconciliation ledger](phase-10-reconciliation.md)):

- **Observer and recovery.** The shared place and time reset to current only after an uninterrupted absence of five minutes or more, with OS permission prompts and the date and location pickers exempt. Location failures keep their cause (services off, permission, timeout), manual search and an explicitly labelled last-known place stay reachable, and the GPS-off dialog offers Ignore (durable until an explicit current-location attempt) and Understood (a reminder after ten minutes while Astr is open, never in the background).
- **Startup.** The static native launch screen, the shared Retry only when required bootstrap work fails, Terms, then the startup route naming only work that is running; the shell opens as soon as the location attempt ends (superseded 2026-11-07: the startup sequence plays first, see the update above).
- **Changed inputs.** Every Home card, sheet, graph layer, hourly row and highlight, each Forecast night, and the object detail with its events and visibility graph is keyed by exactly the inputs it uses. A new place or date is a loading value in the first frame, late replies are dropped, a same-key refresh is quiet, and astronomy never waits for weather.
- **Availability.** Weather and zone eligibility withhold only the verdict and the sky picture, with a local reason and a Retry only where retrying can help. A catalogue miss in the 32-object seed is missing coverage, never absence; a null astronomy event is unknown.

**Still open, none of it closed by tests:** simulator and physical-device runs (GPS prompts and services, startup, five-minute return, Home, Forecast and object detail), live Red Mode, 200% text and reduced-motion review, and mobile visual acceptance (`.planning/WINDOWS.md`). Phase 11 owns typed astronomy events and heights; catalogue sources, breadth and caches are Phases 12 to 18; the nightly Forecast model and migrated-screen acceptance are Phase 19; physical-device release qualification is Phase 20. The weather age policy has no cutoff and is an explicit bounded uncertainty. The native launch screen still shows the legacy 64 px glyph, which needs an owner artwork decision (superseded 2026-11-07: it is now a plain ground with no mark). Phase order in [next steps](next-steps.md) section 11 is unchanged.

## Phase 10 checkpoint — 2026-11-01 (historical)

The active baseline is the completed fourteen-plan design-system migration and JPL DE442s engine, not the historical next-session tasks below. Phase 10 plan 10-01 adds the Home cloud current-input guard and shared loading placeholder. See [the reconciliation ledger](phase-10-reconciliation.md) for current evidence and open acceptance; historical test counts below were not rerun as a whole. Plans 10-02 to 10-11 extended the guard to its named consumers without replaying completed UI/JPL work (see above). Physical-device qualification and mobile visual acceptance remain open.

**Startup (plan 10-07, 2026-11-02).** Startup now follows real work; see [runtime contracts](runtime-contracts.md), Startup and readiness. The sequence is: the static native launch screen while time zones, localization and storage initialise (`AppBootstrap`); the shared startup screen only if that required work fails, with Retry; Terms if not yet accepted; the startup route (`SplashScreen` over `AstrStartup`) naming **Loading sky data** or **Finding your location** only while that work runs; then the shell as soon as the location attempt is terminal, with the shell's manual/last-known recovery after a failure. The three-loop Lottie gate, the immediately-set initialized flag, the router rebuild on every launch result, the forced add-location redirect and Home's one-shot launch toasts are gone. Loader audit: no Lottie is referenced in `lib/`; ordinary loading is the shared accent ring and startup the shared star. `assets/lottie/loader.json` and `assets/lottie/logo.json` and the `lottie` dependency are now unused and were left in place, not removed (superseded 2026-11-07: removed). The native launch screen (`flutter_native_splash` in `pubspec.yaml`, generated into `android/app/src/main/res/drawable*/`, `values*/styles.xml` and `ios/Runner/Assets.xcassets/LaunchImage.imageset`) is static and claims no progress, but it still shows the legacy 64 px network glyph `assets/img/logo.png` on `#0A0A0B`, not the current Astr icon. Replacing it needs an owner decision on the native artwork's size and Android 12 icon mask plus regenerated platform resources; it was not changed (superseded 2026-11-07: regenerated as a plain `#000B17` ground with no mark). Native-to-Flutter handoff, cold and warm starts, the permission prompt and slow or failing initialization are covered by controlled tests only; no simulator or device run was made, and Phase 20 device qualification remains open.

Wrapped up as a verified checkpoint at the owner's request. Resume implementation on `feat/reliability-foundation`; do not restart planning or assume the working changes are accepted. Implementation checkpoint committed as `4e32e35` on `feat/reliability-foundation`; no deployment was made. Read `website/AGENTS.md`, [next steps](next-steps.md), [runtime contracts](runtime-contracts.md) and [execution readiness](execution-readiness.md).

## Binding decisions

- Follow the design system in `website/` strictly, including proportions, scale, materials and interactions. Website component documentation precedes component migration. Satoshi headings/component labels, Inter body text, mini cards 144 × 165. Existing application code is not an alternative authority.
- Rebuild and validate the zone database before launch. Missing coverage must never imply pristine sky (superseded 2026-11-07 for the zone table: an absent cell is implicit Zone 1; a failed or unreadable lookup still never implies pristine sky). Legacy rollback does not waive launch validation.
- Shared location/time defaults to fresh current context on genuine open/resume; fallback to a stored location requires explicit selection. Manual selection wins over late asynchronous results.
- Weather retains today ±10 local days (plus or minus 10, 21 nights, the window ending at local noon of day plus 11; was ±2 until Phase 19) for the selected location and two recent other locations; extras expire after six days without a visit. Foreground refresh is every 30 minutes.
- Catalogue scope, 40-object Recents, source-rights and zero-operating-cost gates remain as documented. Do not reopen settled product decisions. No GSD workflow was requested.

## Initial checkpoint history (superseded by later implementation below)

**Observer:** injectable last-location storage and clock; explicit fallback choice; selection generation guards; current/manual time modes; IANA timezone and DST-aware weather window. Smart launch uses the shared observer rather than acquiring separate GPS. Home no longer overwrites manual selection with a late launch result. Location selection UI offers the last-known location explicitly. Lifecycle handling now distinguishes permission interruptions and uses a 30-second paused threshold for resume acquisition; unit tests cover the policy, while physical-device behaviour remains unverified.

**Zones:** typed unavailable reasons, validation and in-flight deduplication; stale provenance and persistence status; removed pristine fallback. The actual Worker used HTTP 200 with `implicit: true` for absent cells: the client now rejects it and requires matching H3 identity (superseded 2026-11-07: an absent cell is implicit Zone 1 and the client accepts it, see the update above). New cache keys `zone_explicit_v1_*` ignore legacy entries that cannot distinguish implicit fake Zone 1 from measured data. Worker source now returns missing coverage as 404; it is not deployed (superseded 2026-11-07: the Worker source now answers 200 with `implicit: true` for an absent cell; still not deployed). This is transitional validation, not the versioned B3 dataset release.

**Weather:** one hourly cache feeds current and daily weather. Versioned cache keys, per-hour fetch timestamps, selected-plus-two retention, six-day expiry, deduplication, backoff and late-write guards are implemented. Open-Meteo requests Unix timestamps with boundary guard days, validates arrays and skips invalid/missing hours. Local retention trims to the five-day window. Merging uses UTC epoch keys after a test exposed timezone-object equality duplicates. Forecast now reads the shared repository. Legacy background refresh was redirected to eligible cache locations, and was subsequently deferred to preserve foreground-only cache ownership (see below).

**Presentation and calculations:** unavailable/stale inputs no longer produce the home verdict or a pristine zone display. Context changes guard visibility results and object graph updates. Moon calculation failures no longer become a new moon in the changed paths. Header place label restored; highlights test updated to expect the existing explicit empty state. These are behaviour fixes, not completed component/design migrations. Other fallback and mock graph paths remain to audit.

**Design foundation:** seven `website/content/flutter/astr_*.dart` token files copied byte-for-byte into `lib/core/design/`, with a mirror test. Do not format the copies independently. Aliases, theme, font packaging, token guard, nav and full component migration are still pending.

## Verified checkpoint — final wrap-up, 2026-10-11

This supersedes the earlier 518/532-test counts and outdated resume tasks. The owner requested an accurate wrap-up before moving to a new session. Reliability work has a passing automated checkpoint; **R2/R3 and the full A foundation are not accepted as complete**. Implementation checkpoint committed as `4e32e35` on `feat/reliability-foundation`; no deployment was made.

| Check rerun at wrap-up | Result | Limit |
| --- | --- | --- |
| `flutter test --reporter expanded` | **537 passed, 29 skipped, 0 failed** | Native/device skips remain |
| `flutter analyze lib` | **673 findings, 0 errors**, exit 1 | Warnings and informational findings remain |
| `npm test` in `cloudflare/` | **14 passed** | No Worker deployment |
| `npm run check` in `website/` | **Passed**, all 56 source copies match | Does not establish production build or visual acceptance |

Durable counts, analysis severity breakdown and SHA-256 hashes of the changed application/test/Worker files are in [reliability-checkpoint.json](data/reliability-checkpoint.json). Logs from these runs: `/tmp/astr-wrap-tests.log`, `/tmp/astr-wrap-analyze.log`, `/tmp/astr-wrap-website-check.log`. Temporary logs are not durable evidence. Earlier baseline counts remain in [execution-baseline.json](data/execution-baseline.json); the old `/tmp/astr-planning-tests.log` was overwritten and is not evidence.

Code generation previously completed successfully (21 seconds, 16 outputs). Generated provider changes are source hashes; the smart-launch mock reflects the repository interface. The four deleted Mockito files have no remaining test references or generation annotations in their former callers. The full suite passes without them. Do not regenerate them merely because they appear deleted.

## Completed since the initial pause

- **Background cache ownership is resolved by deferring background refresh.** WorkManager callbacks now finish without accessing Hive; initialization cancels the previously registered task. Foreground open/resume and interval refresh own the cache. Background refresh may return only with a single-writer design. The old `WeatherBackgroundSyncService` is unused legacy code.
- Last-known selection and later place-name resolution preserve the original `recordedAt`.
- Weather restore skips malformed/out-of-range rows individually, clamps future visits and drops a selected id without a visit. Future fetch times are stale. Tests cover repeated same-coordinate visits and half-hour timezone coverage with on-the-hour data.
- Resume policy is extracted into `shouldReacquireOnResume` and the 30-second threshold, with unit tests. Device permission-dialog behaviour is still unverified.
- `VisibilityServiceImpl` fails when the moon curve is shorter than the object curve rather than assuming no moonlight.
- Remote-zone malformed-value fixtures now include the correct H3 identity, so they reach value validation. Separate cases cover missing/wrong identity, invalid zone range, negative ratio and invalid SQM. Five added cases account for the increase from 532 to 537 passing tests.
- Website source copies are synchronized and the consistency check passes. New files were formatted in the prior session; broad reformatting of existing files was deliberately avoided because HEAD itself is not format-clean. Token mirrors must remain byte-identical.

## Observing night — 2026-10-11, later session

`getNightWindow` is replaced by `getObservingNight`, returning `ObservingNight` (`NightInterval` with real sunset/sunrise flags, or `NoNight` for polar day), framed local noon to local noon. Missing events are bounded by the frame and flagged, never invented. `nightWindowProvider` waits for a resolved selection; the unused `graph_timeframe_provider.dart` (fabricated now→+12 h fallback) is deleted. Prime view returns null, the object graph and conditions sheet show "The Sun does not set on this date." for `NoNight` (temporary text state, not a design-system component). Checks: `flutter test` **546 passed, 31 skipped, 0 failed**; `flutter analyze lib` **670 findings, 0 errors**. Polar behaviour is verified only against a scripted Sun; the two native Tromsø cases are skipped and need device evidence. The checkpoint JSON hashes were not regenerated for this change.

Website follow-up: the commit above changed two mirrored files without syncing them. The mirrors and the planets page (prose and excerpt symbols `getObservingNight`, `observingNightFor`) were synced in a separate commit.

## Weather data envelope and observer elevation — 2026-10-11, later session

`lib/core/data/data_envelope.dart` defines the contract's `Availability`, `FailureReason`, `Provenance` and `DataEnvelope<T>`. Weather is the first adopter: Open-Meteo responses must carry grid identity (`latitude`/`longitude`, else malformed); `elevation` is kept only when plausible, otherwise unknown. `WeatherRepositoryImpl.fetchForecast` (`IWeatherSource`) maps Dio/format failures to typed reasons. `CachedWeatherRepository.getForecast`/`refreshForecast`/`cachedForecast` return envelopes (available/partial/stale/unavailable); a failed refresh keeps data with its reason, unpersistable data is flagged `persistenceFailure`, and hours from a different grid cell are never merged. Cache key bumped to `weather_v3_hours_*` (grid + provenance stored); v2 hour entries are discarded on prune, visit metadata is unchanged. `getHourlyForecast` remains as an adapter, so screens are unchanged. `observerElevationProvider` derives elevation (source `weatherGrid`, with provenance) from `weatherForecastProvider`; unknown elevation is unavailable, never 0 m. Not yet consumed by the sky model or topocentric calculations, and not yet part of `AstrContext` itself. Zones and catalogue do not use the envelope yet.

Checks: `flutter test` **566 passed, 31 skipped, 0 failed**; `flutter analyze lib` **665 findings, 0 errors**; website `npm run check` passed (56 copies match), `tsc --noEmit` and `eslint` clean, webpack and turbopack builds passed, production server returned 200 for `/`, `/planets-sky`, `/weather-clouds`, `/sky-states` with the new excerpts. Builds ran in a scratch copy so `website/.next` was not touched.

## Zone and light-pollution envelope — 2026-10-11, later session

`CachedZoneRepository.getZone` returns `DataEnvelope<ZoneData>`: available (fresh cache or remote, provenance with H3 cell, `legacy-unversioned` release, schema 1, fetch time), `missingCoverage` with no payload (superseded 2026-11-07: an absent cell is the Zone 1 payload, the zone envelope no longer has this state), unavailable with typed reason, stale with the refresh failure when an older measured value exists, and `persistenceFailure` when a measurement cannot be stored. Unexpected transport errors and unreadable storage are handled rather than thrown. `getZoneData` remains as an adapter for smart launch and the prefetch services. `ILightPollutionService.getLightPollutionData` maps the zone envelope; `getLightPollution` remains as an adapter used by `visibilityProvider`. The unused `LightPollution.fromJson` (defaulted missing SQM to 22.0, a fabricated pristine value) is deleted. Website zone excerpts on the light-pollution and offline pages now show `getZone` and `_load`.

Checks: `flutter test` **578 passed, 31 skipped, 0 failed**; `flutter analyze lib` **664 findings, 0 errors**; website check, `tsc`, `eslint`, both builds and production HTTP (200 for `/`, `/light-pollution`, `/offline`, `/planets-sky`, `/weather-clouds`) passed in a scratch copy. Found but not changed: the offline page still says weather keeps "hourly and seven-day forecasts" and quotes legacy weather cache/sync files (`weather_cache_key`, pruning, background sync) that no longer describe the foreground five-day cache.

## Observer selection — 2026-10-11, later session

`AstrContext.origin` (`SelectionOrigin`: current fix, manual, last-known) replaces the boolean; `isCurrentLocation` is a getter. Choosing the stored fix now records `lastKnown`. `observerSelectionProvider` (`lib/core/providers/`) composes `ObserverSelection`: context (place, origin, time mode, UTC instant, IANA timezone, generation), `ObservingNight` (observing date = its civil date) and elevation envelope. Elevation is null while it reloads, so a previous place's elevation is never paired with a new place (tested across a switch). Kept outside `AstrContext` because elevation comes from weather, which depends on the context. No UI changed. Checks: `flutter test` **581 passed, 31 skipped, 0 failed**; `flutter analyze lib` 664 findings, 0 errors; no mirrored files touched.

Owner rule recorded 2026-10-11: new components go website documentation → app design system → screen; no one-off screen UI. The temporary "The Sun does not set on this date." text in the conditions sheet violates this and must be replaced by a documented empty/unavailable component.

## Design-system makeover — 2026-10-11, later session

Owner direction: build the new look strictly through the design system; every component goes website page → Flutter component in `website/content/flutter` (mirrored byte for byte into `lib/core/design`) → screen. Agent rules updated (`website/AGENTS.md`; root `AGENTS.md` locally). App and website commits are separate; history was split accordingly (backup branch `backup/pre-split-7d8b31c`).

Done, each with its website commit first and verification (check, `tsc`, lint, both builds, `check -- --http prod`, screenshots) and app tests:
- A3: Inter 4.1 (400, 600) bundled with its OFL notice and registered licence; Satoshi stays fetched.
- Roles: `astr_roles.dart` (`AstrRoles`, `AstrText`) mirrors the `app-ui.css` roles; the components overview documents them.
- A4: `AppColors`/`AppSpacing`/`AppTypography` are deprecated aliases of the roles and scale; `AppTheme` is built from roles; FlexColorScheme removed. Conversions are listed in the commit message.
- A5: token guard test with a shrinking allow-list (39 files left).
- A6: `astr_widgets.dart` (cloud bar, visibility, moon, time cell, conditions card, sky hero) with stale/loading/unavailable states; `astr_nav.dart` (nav bar, top bar); glass surface fix (cards now show their fill).
- C1: shell rebuilt on `AstrTopBar` and `AstrNavBar`.
- B1: `SkyVerdictCalculator` and `skyVerdictProvider` feed `AstrSkyModel` with real hourly inputs (legacy radiance chain until B3).
- C2 (partial): home hero, conditions, visibility and moon cards use the components; times are in the observed place's zone; no invented verdicts, moons or clear skies.

Checks at this point: `flutter test` 619 passed, 31 skipped, 0 failed; 0 analysis errors. State copy and the sky hero wording are proposals for owner review.

Remaining for the new look, in order: home layout (fixed 144 mini cards), the place line under the top bar and the highlights feed (pages to write), sky state background migration, conditions/cloud/object graphs on real data (then B5 deletes DarknessCalculator, QualitativeConditionService, prime_view_calculator; QualitativeConditionService was removed in Phase 19 plan 19-19), the atmospherics and celestial sheets, forecast, catalogue, profile, location and splash screens (Appendix B), then removing the deprecated aliases.

## B6/D2 migration boundary — first slice (superseded by Swiss removal below)

The owner explicitly prioritised the astronomy replacement before expanding astronomy-dependent graphs. Swiss Ephemeris is being removed, not adopted as the rebuilt app's engine. Do not spend subsequent sessions polishing its implementation; temporary fixes must unblock migration or prevent incorrect outputs and must be labelled as such.

Implemented the first migration slice:
- `IObservingEphemeris` is the provider's public type; Home/night/highlight/catalogue callers depend on this interface and the existing `CelestialBody` enum. The sky-verdict provider no longer imports `sweph`.
- Swiss enum translation stays inside the temporary backend via `legacySwissBody`. Unsupported catalogue identities no longer fall through to Swiss's fixed-star enum without a star identity.
- A guard test rejects Swiss imports outside the five temporary backend files. Sky-verdict tests now inject a fake implementing the interface without extending the Swiss implementation.
- Generated test doubles and the two affected website source mirrors are refreshed. Code generation also refreshed the previously stale smart-launch mock for the zone-envelope methods.

Verification: **616 tests passed, 31 skipped, zero failed**; `flutter analyze lib` reports **869 findings, zero errors**; website consistency check passes with **53 matching source copies**; `git diff --check` passes. The older 619-test report precedes deletion/replacement of header tests in `d9011c9`; it is not the current suite count. Application analysis warnings/info remain; these counts do not certify scientific accuracy. Full website builds, screenshots and device checks were not rerun for this API/source-mirror-only change.

This is a migration boundary, not the finished engine. `sweph` still exists in `pubspec.yaml`, lockfiles and both backend implementations. The interface deliberately exposes existing semantics; typed event absence, observer elevation, frame/time-scale conventions and provenance still need the D2 scientific contract. See [astronomy replacement](astronomy-replacement.md) for the caller inventory, researched source options and acceptance sequence.

## B6/D2 reader prototype — latest checkpoint

Completed the bounded investigation authorised after the boundary migration. A pure-Dart type-2 SPK reader exists under `lib/core/engine/ephemeris/` but is **not connected to the app**. A pinned 32,701,440-byte DE442s file in `/tmp/astr-de442s.bsp` was compared with independently generated CSPICE reference vectors. The committed fixture contains 600 vectors with source hash, frame, time scale, units and predeclared reader tolerances. Dart VM and dart2js/V8 both pass; maximum position-component disagreement is about 0.06 mm. This is same-kernel implementation parity, not independent physical sky accuracy.

**625 tests passed, 31 skipped, no failures**. New reader/tooling/tests analyze with no findings. The earlier 616 count is historical. See [ephemeris-reader-checkpoint.json](data/ephemeris-reader-checkpoint.json) and [reproduction commands](../scripts/ephemeris/README.md). Temporary Python environment uses SpiceyPy 8.2.0 / CSPICE N0067; no new app dependency, kernel asset or runtime backend was activated. Kernel/reference tooling validates the pinned hash before use.

Dart is the leading experimental candidate, not the production selection. DE442s lacks Mars/outer-planet centres, which the reader explicitly rejects instead of substituting barycentres. Time conversion, Earth rotation, observer altitude/frame, apparent corrections, events, photometry and the other catalogue families are not implemented by this reader. Device memory/performance and browser/WASM qualification remain open. Full-buffer copies are acceptable for this experiment only; desktop RSS is not a phone budget.

## B6/D2 time/observer/light-time layer — latest checkpoint

Implemented bounded UTC/TAI → TT/TDB conversion, explicit-ellipsoid body-fixed site geometry and converged Newtonian reception light time. They remain experimental and disconnected from the app. **654 full-suite tests pass, 31 skip; 38 focused ephemeris tests pass; new prototype code analyzes cleanly.** Nine UTC, eight TT and ten geodetic fixtures pass; 40 CSPICE `CN` vector comparisons pass and emission-before-coverage requests are rejected. Regenerated fixtures are byte-identical. [Current evidence](data/observer-layer-checkpoint.json) supersedes the 625 count for the full suite.

Important finding: weather elevation is mean-sea-level height, not ellipsoidal height. Do not silently use it in geodetic/topocentric calculations. Current/future leap-second validity, UT1/Earth orientation, frame transformation, stellar aberration, deflection, refraction, event and photometric models remain unqualified. The UTC fixtures are historical and do not establish a current production offset policy.

A [centre-kernel shortlist](data/ephemeris-centre-candidates.json) is extracted from the official NAIF summary for Mars through Pluto. No large satellite binaries were downloaded or adopted. Some also carry Sun/Earth/barycentre segments, so load order must not silently override the chosen planetary solution. The next layer must establish explicit source/coverage ownership. See [the replacement plan](astronomy-replacement.md) for precise boundaries and next gates.

## B6/D2 stellar aberration — latest checkpoint

Finished the interrupted stellar-aberration step: `lib/core/engine/ephemeris/stellar_aberration.dart` (CSPICE `stelab` model) now compiles (explicit `fold<double>`), and its 40 CSPICE `CN+S` comparisons pass in unit tests and end to end with the pinned kernel (max 3.34e-6 km against a predeclared 1e-5 km). The regenerated layer fixture is byte-identical. Still disconnected from the app and geocentric only. **696 full-suite tests pass, 31 skip, 0 fail; 0 analysis errors.**

## B6/D2 Earth orientation — latest checkpoint

Chose and recorded the Earth-orientation policy (proposal for owner review: IAU 2006/2000B, GAST without complementary terms, no polar motion, UT1 as input bounded by UT1 = UTC, MSL height kept as an error budget) and ported it from ERFA 2.0.1 into `lib/core/engine/ephemeris/earth_orientation.dart` (BSD-3 notice in `NOTICE`). Parity with ERFA 4.3e-14 rad; model cost against IAU 2006/2000A 2.2 mas. Still disconnected from the app. Next: the topocentric chain validated against CSPICE ITRF93 with real Earth-orientation data. See [the replacement plan](astronomy-replacement.md).

## B6/D2 topocentric chain — latest checkpoint

`lib/core/engine/ephemeris/topocentric.dart` gives topocentric altitude/azimuth from the Dart reader, Earth orientation, light time and aberration. Independent check against CSPICE `azlcpo` (ITRF93 with measured Earth orientation): 180 cases, **0.43″** max with IERS UT1, **8.8″** with UT1 = UTC, distance within 12 m, all inside predeclared limits; regeneration byte-identical. **740 tests pass, 31 skip, 0 fail.** Still not wired to the app. Next: refraction and rise/set events with typed outcomes, centre supplements, then an `IObservingEphemeris` implementation on this chain.

## B6/D2 rise/set events — latest checkpoint

`lib/core/engine/ephemeris/horizon_events.dart`: event altitudes (Sun −0.8333°, Moon −34′ minus semidiameter, points −34′; proposal for owner review), a typed search (events, always above, always below) and display refraction. Against the same definitions on CSPICE altitudes: 72 windows, 0 outcome mismatches, 132 events within 0.15 s; regeneration byte-identical. **747 tests pass, 31 skip, 0 fail.** Not wired to the app. Next: `IObservingEphemeris` on this chain, centre supplements, mobile performance, then caller migration and Swiss removal.

## B6/D2 JPL engines and Swiss removal — latest checkpoint

The owner approved bundling unmodified DE442s (32.7 MB) with system barycentres for Mars to Pluto. `observingEphemerisProvider` and `astroEngineProvider` now serve `JplObservingEphemeris` and `JplAstroEngine`; the observing-night selection is pure (`domain/logic/observing_night_logic.dart`) with the twelve scripted edge cases; magnitudes are ported from Astronomy Engine (MIT, in `NOTICE`). Swiss Ephemeris is deleted from code, `pubspec.yaml`, lockfiles, Pods and plugin registrants, and the boundary test rejects its return. **757 tests pass, 12 skip, 0 fail.** Simulator debug: kernel load 205 ms; Home shows correct London sunrise/sunset and Moon. Commits `55e0028`, `0de7480` and the records commit that follows. Release APK and iOS builds contain no Swiss code, library or symbol. A 2.1 GB release bloat (zone pipeline output under `assets/db/`, plus unused `assets/maps/`) is fixed: the app bundles only `assets/db/astr.db`, the pipeline writes to git-ignored `data/zones/`, and release builds are APK 129.5 MB and iOS 78.0 MB. Details are in [astronomy replacement](astronomy-replacement.md#app-wiring-and-swiss-removal--2026-10-12).

## Next session: start here

1. **B6/D2 follow-ups**: typed event outcomes through `IObservingEphemeris` (the search already has them; the interface still returns null), observer ellipsoidal height through the interface, release-mode timing on a physical device, and the owner's review of the event-altitude, UT1 = UTC and height policies. Planet centres need satellite kernels if ever required beyond 0.11″.
2. Verify the highlights feed now fills on real positions (it was below the fold in the last screenshot), then continue C2: highlights and the graphs on real data.
3. Finish remaining R integration: adopt envelopes for catalogue and remaining screen/service adapters, dataset integrity and typed event failure/absence. Preserve completed observer selection, observing-night and weather/zone envelope work.
4. Continue C2 from the actual latest state: fixed mini cards, top-bar place/freshness caption and documented sky background are already implemented in `d9011c9` with mirrors in `9b971fe`. Highlights and real-data graph migrations remain; components still follow website → Flutter component → screen. Do not redo Inter packaging, aliases/theme, token guard, shared widgets or navigation.
5. Complete remaining visual/device qualification and later screens; remove deprecated aliases as their callers migrate. Keep app and website commits separate, and preserve local `CLAUDE.md`/`.planning` work.

Catalogue D0, B3 calibration/rebuild and scientific release gates remain open. No deployment or production dataset publication is implied by these tests.

## Workspace and remaining inputs

Pre-existing edits included `.gitignore`, `CLAUDE.md`, `NOTICE`, `README.md`, `docs/next-steps.md`, website guidelines/science pages/manifest/check tooling/navigation, and untracked catalogue planning, reports, scripts and pages. Do not revert them. The implementation/test changes are captured in commit `4e32e35`. Documentation ignore exceptions now expose this handoff, readiness, runtime contracts and baseline JSON for future scoped commits.

No production Worker deployment, dataset publication, bulk source adoption or messages to providers are authorised by this handoff. Catalogue source rights, enforced zero-cost delivery, rebuilt zone validation, tracking removal and physical-device evidence remain open. Clarity is still present; do not claim no tracking yet. Inter is bundled and licensed; Satoshi remains fetched, with release packaging still to verify; preserve the licence evidence referenced in readiness before temporary files disappear.

Physical Android/iOS models and a real public JPL contact were requested but not supplied. They do not block local foundation work. Resume without asking the owner to reconfirm the design system or already-authorised implementation.
