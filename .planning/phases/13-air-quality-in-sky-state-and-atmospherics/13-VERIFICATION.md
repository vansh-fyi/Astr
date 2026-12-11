---
phase: 13-air-quality-in-sky-state-and-atmospherics
verified: 2026-12-09T12:00:00Z
status: passed
score: 10/10 must-haves verified
covered_files:
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-01-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-01-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-02-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-02-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-03-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-03-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-04-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-04-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-05-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-05-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-06-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-06-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-07-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-07-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-08-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-08-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-09-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-09-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-10-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-10-SUMMARY.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-11-PLAN.md"
  - ".planning/phases/13-air-quality-in-sky-state-and-atmospherics/13-11-SUMMARY.md"
  - "NOTICE"
  - "lib/core/design/astr_list.dart"
  - "lib/core/design/astr_widgets.dart"
  - "lib/core/utils/astr_sky_model.dart"
  - "lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart"
  - "lib/features/dashboard/data/repositories/air_quality_repository_impl.dart"
  - "lib/features/dashboard/data/repositories/cached_air_quality_repository.dart"
  - "lib/features/dashboard/domain/logic/sky_verdict.dart"
  - "lib/features/dashboard/presentation/providers/air_quality_provider.dart"
  - "lib/features/dashboard/presentation/providers/sky_verdict_provider.dart"
  - "lib/features/dashboard/presentation/widgets/air_quality_words.dart"
  - "lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart"
  - "lib/features/dashboard/presentation/widgets/conditions_card.dart"
  - "lib/features/dashboard/presentation/widgets/home_sky_hero.dart"
  - "scripts/astr_sky.py"
  - "test/fixtures/astr_sky_model.vectors.json"
  - "website/content/components/list-row.mdx"
  - "website/content/flutter/astr_list.dart"
  - "website/content/source/lib/features/dashboard/data/repositories/cached_air_quality_repository.dart"
  - "website/content/source/lib/features/dashboard/presentation/providers/sky_verdict_provider.dart"
  - "website/content/source/lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart"
  - "website/content/weather-clouds.mdx"
  - "website/src/components/app/app-foundations.tsx"
  - "website/src/components/app/app-ui.css"
covered_digest: "v3:sha256:027fa7b823b627393edc438aa7068fa82e363df7075dec9adb977bfa06211c09"
behavior_unverified: 0
overrides_applied: 2
overrides:
  - must_have: "AIR-04: People see an accessible AQI badge inside the existing cloud-cover bar, with independent loading, stale and unavailable states; cloud percentage and track keep their original meaning (original wording: the badge is shown to people on Home)"
    reason: "Owner removed the Home AQI badge during UAT and chose to keep the removal and amend the requirement; the badge remains an optional foot of the design-system cloud bar (AstrCloudBar.aqi) with its three states, but no screen supplies it"
    accepted_by: "owner"
    accepted_at: "2026-12-08"
  - must_have: "AIR-05: Atmospherics shows the AQI value, named standard/category, valid time, source/freshness and an explanation of aerosol effects"
    reason: "Owner removed the 'Air and the sky' explanation row and the 'Air quality data' source row (and the valid-time wording) from the Atmospherics sheet and chose to amend the requirement to the delivered subset; the data credit lives on the website Accreditation page opened from Settings"
    accepted_by: "owner"
    accepted_at: "2026-12-08"
re_verification:
  previous_status: passed
  previous_score: 10/10
  gaps_closed: []
  gaps_remaining: []
  regressions: []
gaps: []
deferred: []
warnings:
  - id: W-4
    truth: "Retry offered only when a request can run"
    reason: "The 3 h age gate does not consult the provider backoff after a failed refresh (cached_air_quality_repository.dart), so a hole in a reading older than 3 h during a backoff window can still offer a Retry that makes no request. Narrow residual, unchanged."
  - id: W-7
    truth: "WR-01 residual behaviour"
    reason: "After a failed cache write the first reply carries the data in memory, but a later read during the refreshInterval backoff finds nothing retained (the box is unwritable) and answers failed(persistenceFailure), so AQI and AOD show as unavailable and the verdict falls back to the disclosed clear-air default until the box recovers. Disclosed and non-blocking (D-05); the refetch loop itself is closed."
  - id: W-8
    truth: "usableAirQuality antimeridian"
    reason: "_sameCell compares longitudes without wrap-around, so a place within 0.5 degrees of the 180th meridian whose grid centre sits on the other side is treated as another cell while the forecast reloads; the verdict then computes once without the held hours and recomputes when the forecast settles. Cosmetic and transient."
  - id: W-5
    truth: "Test stability"
    reason: "moon_mini_card_test.dart 'a kernel that could not be read offers one Retry...' failed once in an earlier run; not a Phase 13 file."
  - id: W-6
    truth: "Bookkeeping"
    reason: "REQUIREMENTS.md still shows AIR-01..AIR-05 unchecked and Pending (lines 27-31, 116-120); the orchestrator should tick them now that the phase passes."
  - id: SHIP-02
    truth: "Release gate, not a Phase 13 truth"
    reason: "UAT test 6 deferred: Open-Meteo commercial-use terms and the Copernicus attribution sentence are unconfirmed. In-app attribution is in the info dialog on both readouts (CAMS via Open-Meteo.com with a link) and on the Accreditation page."
human_verification: []
---

# Phase 13: Air quality in sky state and Atmospherics Verification Report

**Phase Goal:** Add validated aerosol-aware sky state and independent AQI presentation for the selected observer.
**Verified:** 2026-12-09
**Status:** passed
**Re-verification:** Yes (final). Source changed after the previous report in commit 7afb942: WR-01 fix in `cached_air_quality_repository.dart`, `usableAirQuality` in `sky_verdict_provider.dart`, NOTICE wording, `list-row.mdx` prose, website source mirrors.

## Verdict

The commit 7afb942 changes were verified independently and hold: a failed cache write now backs off for `refreshInterval`, records `persistenceFailure`, does not notify (so no rebuild-refetch loop), and a held forecast is used by the verdict while loading only for the same grid cell. The data, model and storage half of the phase (AIR-01, AIR-02, AIR-03) is otherwise unchanged and verified. The presentation half is judged against REQUIREMENTS.md as it now reads. The new info button, the dialog content, the byte-for-byte website mirrors and the React twin exist, are wired and are covered by passing tests. No gaps. The two earlier accepted overrides remain in the frontmatter.

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | SC1 / AIR-01 / AIR-02: validated CAMS fetch, bounded cache, dedup, backoff, epoch-safe writes | VERIFIED | `cached_air_quality_repository.dart:362-377` (read): `persisted` is set false before the rethrow inside `_serial`; when false, `_retryAfter[id] = fetchedAt + refreshInterval`, `_lastFailure = persistenceFailure`, the reply is `_envelope(stored)` with that reason and `_notify()` is not reached. `refreshForecast` honours `_retryAfter`, so rebuilds make no second request. New test (`cached_air_quality_repository_test.dart`, closed box: 0 notifications, `fetchForecast` called once, reason `persistenceFailure`) passes in my run. Dedup, epoch checks and window pruning unchanged |
| 2 | SC2 / AIR-03: AOD550 drives moonlight extinction and stellar loss; baseline zone unchanged; AQI is not optical depth | VERIFIED | `python3 scripts/test_astr_sky.py`: 28 tests OK (re-run); `sky_verdict.dart` unchanged |
| 3 | SC3 / AIR-04 (amended): accessible AQI badge as an optional foot of the cloud bar with independent loading, stale and unavailable states; percentage and track unchanged; Home does not show it | VERIFIED (original wording PASSED (override)) | `AstrCloudBar.aqi` unchanged and tested in `astr_widgets_test.dart`; no `aqi` reference in `conditions_card.dart` or `home_sky_hero.dart` |
| 4 | SC4 / AIR-05 (new text): Atmospherics shows the AQI value with named standard and category, and a haze readout; the standard and unit are named in the dialog, not on the readout face | VERIFIED | `atmospherics_sheet.dart:206-258`: AIR QUALITY readout value `$aqi`, detail `AstrAqiCategory.fromUsAqi(aqi).label`, no badge; HAZE readout value and `hazeDetail`, no badge. Test `atmospherics_sheet_test.dart:1109-1118` asserts `(data, badge null, '42', 'Good')` and `onInfo` non-null. The standard is named in the dialog text ("US AQI is a health index...") and in the info button's spoken name ("About air quality, US AQI"); the haze dialog names "aerosol optical depth (AOD) at 550 nm" |
| 5 | SC4 / AIR-05: missing aerosol inputs produce disclosed partial/unavailable results | VERIFIED | `air_quality_words.dart` unavailable statement "Haze unavailable, assuming clear air (AOD 0.05) for the selected hour"; `aerosolDefaultedHours` feeds the hero note; AQI and AOD fail independently; tests at `atmospherics_sheet_test.dart:1137-1166` |
| 6 | AIR-05 new text: valid time, aerosol explanation and the data credit with a link are in a dialog opened by an info button on each readout | VERIFIED | `AstrReadout.onInfo/infoLabel` (`astr_list.dart:421-477`, assert `onInfo == null || infoLabel != null`); the sheet passes `onInfo` to both readouts in data, stale and unavailable states and not in loading (`info = onInfo != null && !loading`). `_about` calls `showAstrDialog` with the explanation, `Valid ...` and `Updated ...` lines (`validLabel`, `updatedLabel`) and "Air quality data: CAMS via Open-Meteo.com."; confirm "Open Open-Meteo.com" calls `openLink(Uri.parse(ExternalUrls.openMeteo))` (`https://open-meteo.com/`), Close opens nothing. Tests: dialog names standard, times and credit and opens the one URL (`:1171-1187`); Close opens nothing; spoken labels (`:1132-1134`). `validLabel` and `ExternalUrls.openMeteo` now have a UI consumer, so the earlier ORPHANED note is resolved |
| 7 | SC5: science assumptions, references, website-first components, mirrors, evidence | VERIFIED | `diff lib/core/design/astr_list.dart website/content/flutter/astr_list.dart` is empty; `diff lib/.../atmospherics_sheet.dart website/content/source/.../atmospherics_sheet.dart` is empty. React twin `AppReadout` has `onInfo/infoLabel`, info-circle glyph, hidden-from-AT slot and a labelled button; CSS roles `.app-readout-info*` exist; `readout.mdx` documents the props. `list-row.mdx` stale prose fixed (line 14 now generic); NOTICE names the `cams_global` product |
| 8 | D-05: missing/pending/failed air quality never withholds or fails the verdict | VERIFIED | `sky_verdict_provider.dart` now reads `usableAirQuality(aq, selection.location)`: null on no value, held value only when settled or when the loading value shares the selected place's grid cell (within 0.5 degrees); still never throws or withholds. Test "a forecast held over a place switch is not used, but a same-place refresh keeps its hours" passes. `lib/` and `website/content/source` copies are byte-identical (diff) |
| 9 | D-08a: a cached hour is usable only when it covers the selected hour | VERIFIED | Unchanged |
| 10 | W-1 narrowed and W-2 fixed (UAT 5) | VERIFIED | Unchanged; residual W-4 |

**Score:** 10/10 truths verified (AIR-04 and AIR-05 original wordings recorded as accepted overrides); behavior-unverified 0.

### Required Artifacts

| Artifact | Status | Details |
|----------|--------|---------|
| `AstrReadout.onInfo/infoLabel` in `astr_list.dart` | VERIFIED | Substantive (icon in head, 55 px invisible hit square, button semantics inside one merged node), used by `atmospherics_sheet.dart`, tested in `astr_list_test.dart` (taps, loading hides it) |
| `atmospherics_sheet.dart` info dialog, `openLink` seam | VERIFIED | Wired to `showAstrDialog`, `openUrl`, `ExternalUrls.openMeteo` |
| Website mirrors (`flutter/astr_list.dart`, `source/.../atmospherics_sheet.dart`) | VERIFIED | Byte-identical to the app files |
| React twin and CSS (`app-foundations.tsx`, `app-ui.css`) | VERIFIED | Props, glyph, button and focus ring present; website tsc/lint/build reported green by the orchestrator |
| Air-quality service, repositories, providers, sky model, Python reference, vectors | VERIFIED | Unchanged, parity test passes |
| `AstrCloudBar.aqi` / `AirQualityWords.foot` | VERIFIED (by amended AIR-04) | Optional capability with no screen consumer, by owner decision |

### Key Link Verification

| From | To | Status | Details |
|------|----|--------|---------|
| `airQualityInputStateProvider` -> `AtmosphericsSheet` readouts | AIR QUALITY / HAZE | WIRED | Unchanged |
| Readout `onInfo` -> `_about` -> `showAstrDialog` -> `openLink` | Open-Meteo.com | WIRED | Test taps the confirm button and asserts the one URI |
| `airQualityForecastProvider` -> `sky_verdict_provider` -> `SkyVerdictCalculator` | verdict | WIRED | Unchanged |
| Settings -> Accreditation page | website credit | WIRED | `profile_screen.dart` and `external_urls.dart` reference accreditation (commit a96b9fa) |

### Data-Flow Trace (Level 4)

| Artifact | Data | Source | Real data | Status |
|----------|------|--------|-----------|--------|
| Dialog times | `valid`, `updated` | `aq.hourStart`, `aq.fetchedAt` from the cached Open-Meteo reading | Yes; empty line omitted when no reading | FLOWING |
| AIR QUALITY / HAZE value | `aq.usAqi`, `aq.aod550` | air-quality provider | Yes | FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Aerosol reference parity | `python3 scripts/test_astr_sky.py` | 28 tests OK | PASS |
| Readout, widgets, words, Atmospherics, whole dashboard feature | previous run (UI files unchanged since); orchestrator full suite covers them | passed | reported |
| WR-01 and verdict-provider fix | `flutter test --no-pub` on `cached_air_quality_repository_test`, `sky_verdict_provider_test`, `air_quality_provider_test` | 115 passed, all passed | PASS |
| Full suite | `flutter test --no-pub` (orchestrator) | 2281 passed, 12 skipped, 0 failed (reported, not re-run) | reported |

### Probe Execution

No phase-declared probes beyond the Python test above. Skipped.

### Requirements Coverage

| Requirement | Status | Evidence |
|-------------|--------|----------|
| AIR-01 | SATISFIED | Truth 1; standard named `US AQI` in the dialog and the info button's spoken name |
| AIR-02 | SATISFIED | Truths 1, 9; AQI and AOD fail independently |
| AIR-03 | SATISFIED | Truth 2 |
| AIR-04 | SATISFIED (amended text); original wording PASSED (override) | Truth 3 |
| AIR-05 | SATISFIED (current text); earlier wording PASSED (override) | Truths 4, 5, 6 |

All five IDs appear in PLAN frontmatter and REQUIREMENTS.md; no orphaned requirements. `13-SECURITY.md` reports threats_open 0 (T-13-01 to T-13-10 closed); the new dialog adds no network path other than the user-tapped open of a fixed constant URL.

### Anti-Patterns Found

No TBD/FIXME/XXX in the changed source files (grep of the two changed Dart files). No stub: both readouts supply a working `onInfo`. The dialog text is duplicated between the data and unavailable branches of each readout (cosmetic, not a defect).

### Human Verification Required

None. UAT 1-5 passed. The on-device VoiceOver/TalkBack pass (UAT 1) predates the info button; the button's spoken name and merged-node semantics are covered by widget tests (`atmospherics_sheet_test.dart:1124-1135`), so this is recorded as a recommended re-check rather than a blocker. UAT 6 (SHIP-02) is deferred to the release phase.

## Gaps Summary

No gaps. Warnings only: Retry during backoff (W-4), unavailable-while-unwritable-cache (W-7), antimeridian cell match (W-8), an unrelated flaky test (W-5), REQUIREMENTS.md bookkeeping (W-6), and the SHIP-02 release check. W-3c (stale `list-row.mdx` prose) is closed.

---

_Verified: 2026-12-09T12:00:00Z_
_Verifier: Claude (gsd-verifier)_
