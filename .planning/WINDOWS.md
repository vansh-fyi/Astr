---
schema_version: 1
open_count: 31
waived_count: 0
fixed_count: 6
total_count: 37
last_updated: 2026-12-29T08:43:18.890Z
---

# Broken Windows Ledger

> Cross-phase defect register. With `workflow.windows_enforce` enabled, `/gsd-ship` blocks while `open_count > 0`.
> Waive with `gsd-tools windows waive <id> "<reason>"` (reason required).
> Mark fixed with `gsd-tools windows fixed <id>`.

| id | phase | kind | file | line | description | status | reason | recorded_at | resolved_at |
|----|-------|------|------|------|-------------|--------|--------|-------------|-------------|
| 1 | quick-261012-p4h | unrun-verify | .planning/quick/261012-p4h-full-app-redesign-onto-design-system/261012-p4h-14-SUMMARY.md |  | Device visual walk-through not run; no connected mobile device or simulator | open |  | 2026-10-13T07:27:14.192Z |  |
| 2 | 10 | unrun-verify | docs/phase-10-reconciliation.md |  | Plan 10-01 live simulator first-frame and live Red Mode visual review not run; owner mobile visual acceptance remains open. | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T05:18:09.758Z | 2026-12-02T06:25:15Z |
| 3 | 20 | unrun-verify | lib/core/services/device_location_service.dart |  | Physical Android and iOS permission prompts, disabled services, timeout and last-known/manual fallback qualification remains open. | open | Phase 10 simulator checklist confirmed by owner | 2026-11-01T11:43:27.877Z |  |
| 4 | 10 | unrun-verify | lib/core/design/astr_feedback.dart |  | 10-03 shared dialog/toast: live simulator/physical-device review (Red Mode overlay, platform back gesture, screen reader announcement and dismiss, OS large text) not run; only widget renders and headless web captures exist | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T13:48:21.247Z | 2026-12-02T06:25:15Z |
| 5 | 10 | unrun-verify | lib/features/context/presentation/providers/observer_lifecycle_provider.dart |  | 10-04 Task 2 human-check not run: simulator/device OS permission prompt, date/location picker, short switch and genuine five-minute return; only controlled-clock and widget tests ran | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T16:32:14.815Z | 2026-12-02T06:25:15Z |
| 6 | 10 | unrun-verify | website/content/components/conditions-graph.mdx |  | 10-09 visual review not captured: desktop/narrow doc screenshots, simulator sheets (loading/error/partial/NoNight), 200% text, Red Mode, reduced motion | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-02T10:08:11.576Z | 2026-12-02T06:25:15Z |
| 7 | 11 | unrun-verify | lib/features/forecast/presentation/forecast_screen.dart |  | 11-06 human-check not run: app simulator Forecast rows (Moon pill, --%), Red Mode, reduced motion, VoiceOver/TalkBack, keyboard focus and browser 200% text zoom on the Status Forecast cases | open |  | 2026-12-04T06:24:10.610Z |  |
| 8 | 15 | stub | lib/features/catalog/data/artifacts/catalogue_release_reader.dart |  | Installed objects use one generic icon asset per CelestialType until the detail screen is rebuilt in Phase 18 | open |  | 2026-12-18T16:42:04.261Z |  |
| 9 | 15 | stub | lib/features/catalog/presentation/providers/catalogue_recents_provider.dart |  | catalogueRedirectTableProvider is an empty table until a published projection of the ID ledger supplies merges, splits and retirements; applyRedirects is tested but a no-op in production | open |  | 2026-12-18T17:08:48.360Z |  |
| 10 | 15 | stub | lib/features/catalog/presentation/providers/catalogue_recents_provider.dart |  | catalogueProtectedIdsProvider protects no notes because no saved-object reference store exists yet; the note eviction rule is tested with a supplied set | open |  | 2026-12-18T17:08:48.485Z |  |
| 11 | 15 | unrun-verify | scripts/test_catalogue_release.py |  | RealSourceEvidence (15-03) skips until the owner stages the pinned OpenNGC files; no real source count is recorded | open |  | 2026-12-18T17:28:06.149Z |  |
| 12 | 15 | unrun-verify | android/app/src/main/kotlin/com/astr/app/MainActivity.kt |  | 15-05: astr/catalogue_storage freeBytes (StatFs) not compiled or run; ./gradlew fails on this host (JDK 25) and no device was used. Verify on a device in Phase 20. | open |  | 2026-12-18T17:55:17.878Z |  |
| 13 | 15 | unrun-verify | ios/Runner/AppDelegate.swift |  | 15-05: astr/catalogue_storage freeBytes handler only syntax-parsed (swiftc -parse); not type-checked against Flutter or run on a device. Verify in Phase 20. | open |  | 2026-12-18T17:55:17.992Z |  |
| 14 | 15 | unrun-verify | lib/features/catalog/data/artifacts/catalogue_installer.dart |  | 15-05: a full volume is injected as ENOSPC at the write seam, never produced on a real disk; space margins are unmeasured proposals (Phase 20). | open |  | 2026-12-18T17:55:18.110Z |  |
| 15 | 15 | unrun-verify | lib/features/catalog/data/artifacts/catalogue_release_reader.dart |  | 15-05: the reader's pack-dependency refusal and dependency-first pack placement have no test; the fixture release has one pack. Add a two-pack fixture when the builder supports it. | open |  | 2026-12-18T17:55:18.225Z |  |
| 16 | 15 | deviation | docs/catalogue-pack-format.md |  | 15-05: the pack-owned-index missingCoverage case is not applicable to format v1 (the alias index is a core file); documented under Pending expansion. | open |  | 2026-12-18T17:55:18.356Z |  |
| 17 | 15 | unrun-verify | docs/catalogue-build-reproduction.md |  | 15-04: the publication rights guard has accepted a matrix-cleared source-built release only in tests with synthetic data; no real OpenNGC or bright-star release has reached it (needs the owner-staged pinned inputs from 15-03) | open |  | 2026-12-18T18:15:32.780Z |  |
| 18 | 15 | stub | lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart |  | 15-06: no production code produces a retained fetched, orbit or calculated payload or reads the query cache yet; the guarded write path is proven with real Hive in tests and the screens only drop memory copies on eviction. Producers arrive with Phase 16 models and Phase 18 search | open |  | 2026-12-18T18:30:38.414Z |  |
| 19 | 15 | unrun-verify | docs/catalogue-spec.md |  | 15-06: owned-payload and query-response budgets (64 KiB, 128 KiB, 48 h, 4 entries, 32 x 24 KiB, 5 min, 50 candidates) are unmeasured proposals; no device run and no on-disk size after Hive compaction observed (Phase 20) | open |  | 2026-12-18T18:30:38.525Z |  |
| 20 | 15 | unrun-verify | test/features/catalog/data/owned_cache/catalogue_recents_test.dart |  | 15-06: neighbouring-store byte comparison uses stand-ins (a release directory and plain Hive boxes named for saved, pinned, weather, air and Sky Map stores) plus the real identity-notes container, not the real repositories | open |  | 2026-12-18T18:30:38.636Z |  |
| 21 | 16 | deviation | docs/data/natural-satellite-directory.json |  | 460 natural-satellite IDs are not lines of the owner-approved ID ledger; adopt them (reusing the stored IDs) before a release that lets a person save a moon | open |  | 2026-12-19T16:24:33.507Z |  |
| 22 | 16 | unmet-truth | lib/features/catalog/data/services/satellite_observing.dart |  | No satellite element-age limit is measured, so every satellite position and pass is refused (D-10); low orbits also lack a verified WGS84 height source | open |  | 2026-12-19T17:24:01.734Z |  |
| 23 | 16 | unmet-truth | NOTICE |  | CAT-07 audit blocked: NOTICE lacks the NASA/JPL Solar System Dynamics credit and the AIAA 2006-6753 SGP4 citation | open |  | 2026-12-20T06:35:06.444Z |  |
| 24 | 16 | deviation | macos/Podfile |  | Xcode 27.2 rejects MACOSX_DEPLOYMENT_TARGET 10.15; 16-08 built with an environment override to 12.0, project files unchanged | open |  | 2026-12-20T06:35:06.553Z |  |
| 25 | 17 | stub | scripts/ephemeris/qualify_iss_orbit.py |  | compare prints a fixed pending verdict until plan 17-07 feeds SGP4 states to the scoring rule | open |  | 2026-12-20T16:45:06.628Z |  |
| 26 | 17 | deviation | lib/features/catalog/data/repositories/catalog_repository_impl.dart |  | 17-02: the ISS Astr ID 3HMYRPXSJMQGP (NORAD 25544) is not a line of the owner-approved ID ledger; adopt it, reusing the stored ID, before release | open |  | 2026-12-20T17:18:02.262Z |  |
| 27 | 17 | unrun-verify | lib/features/catalog/presentation/screens/catalog_screen.dart |  | 17-02: Objects ISS lookup seen only in Flutter test-engine renders; owner review, device or simulator, Red Mode, large text, reduced motion and screen reader not run | open |  | 2026-12-20T17:18:02.371Z |  |
| 28 | 17 | unrun-verify | lib/core/providers/iss_observer_site_provider.dart |  | 17-03: ISS observer height and its offline retention not run on a device or simulator; no screen reads issObserverSiteProvider until 17-08 | open |  | 2026-12-20T17:36:24.271Z |  |
| 29 | 17 | deviation | lib/core/providers/iss_observer_site_provider.dart |  | 17-03: no refusal for uncertain terrain or an observer above the ground; one elevation cannot show either; owner to accept the stated limits before release | open |  | 2026-12-20T17:36:24.388Z |  |
| 30 | 17 | unrun-verify | lib/features/catalog/data/services/iss_pass_visibility.dart |  | 17-05: ISS viewing intervals not run on a device or phone-timed (10-day prediction 107-171 ms on desktop, on the calling isolate); no person reviewed the Planets and the sky renders (tracer human-check) | open |  | 2026-12-20T18:28:17.295Z |  |
| 31 | 17 | unmet-truth | lib/features/catalog/data/services/iss_pass_visibility.dart |  | 17-05: shadow model (sphere, no atmosphere or flattening) and the twilight rule are unverified against any sighting; owner to review them, the card wording and the added Highest while viewing cell | open |  | 2026-12-20T18:28:17.402Z |  |
| 32 | 18 | unrun-verify | lib/features/catalog/presentation/screens/catalog_screen.dart |  | 18-01 human checks not run: Objects-to-detail transition, narrow and desktop text-field examples, group ordering and long alias wrapping, ISS handoff, Red Mode | open |  | 2026-12-25T15:23:21.269Z |  |
| 33 | 18 | stub | lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart |  | Naked-eye verdict is not computed: the guidance cell reads --:-- with No naked-eye verdict yet until the shared observing-window verdict (18-11, 18-12) replaces CatalogueGuidanceState.verdictPending | open |  | 2026-12-25T21:05:10.604Z |  |
| 34 | 18 | unrun-verify | lib/features/catalog/presentation/screens/object_detail_screen.dart |  | 18-10 detail page: no device run, no TalkBack or VoiceOver pass, no lowest-device timing; fixture screenshots only | open |  | 2026-12-25T21:05:10.721Z |  |
| 35 | 18 | deviation | lib/features/catalog/presentation/providers/object_detail_notifier.dart |  | 18-10: comet and asteroid orbit position is not wired on the detail page; search candidates carry a designation, not the SBDB SPK ID an exact orbit needs | open |  | 2026-12-25T21:05:10.839Z |  |
| 36 | 19 | skipped-test | test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart |  | plus 10: every hour of the night is inside the retained weather window (finding 19-24-F1: the window ends at 00:00 of day plus 11, so the night of plus 10 loses its hours after midnight) | fixed |  | 2026-12-28T12:56:00.049Z | 2026-12-29T08:43:18.775Z |
| 37 | 19 | deviation | lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart |  | finding 19-24-F2: a Retry is offered beside the air-quality pill for a night beyond the provider's data (about plus 4), where it can never succeed | fixed |  | 2026-12-28T12:56:00.166Z | 2026-12-29T08:43:18.890Z |

````json
[
  {
    "id": 1,
    "kind": "unrun-verify",
    "phase": "quick-261012-p4h",
    "file": ".planning/quick/261012-p4h-full-app-redesign-onto-design-system/261012-p4h-14-SUMMARY.md",
    "line": null,
    "description": "Device visual walk-through not run; no connected mobile device or simulator",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-10-13T07:27:14.192Z",
    "resolved_at": null,
    "milestone": "v1.0"
  },
  {
    "id": 2,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "docs/phase-10-reconciliation.md",
    "line": null,
    "description": "Plan 10-01 live simulator first-frame and live Red Mode visual review not run; owner mobile visual acceptance remains open.",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T05:18:09.758Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 3,
    "kind": "unrun-verify",
    "phase": "20",
    "file": "lib/core/services/device_location_service.dart",
    "line": null,
    "description": "Physical Android and iOS permission prompts, disabled services, timeout and last-known/manual fallback qualification remains open.",
    "status": "open",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T11:43:27.877Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 4,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "lib/core/design/astr_feedback.dart",
    "line": null,
    "description": "10-03 shared dialog/toast: live simulator/physical-device review (Red Mode overlay, platform back gesture, screen reader announcement and dismiss, OS large text) not run; only widget renders and headless web captures exist",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T13:48:21.247Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 5,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "lib/features/context/presentation/providers/observer_lifecycle_provider.dart",
    "line": null,
    "description": "10-04 Task 2 human-check not run: simulator/device OS permission prompt, date/location picker, short switch and genuine five-minute return; only controlled-clock and widget tests ran",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T16:32:14.815Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 6,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "website/content/components/conditions-graph.mdx",
    "line": null,
    "description": "10-09 visual review not captured: desktop/narrow doc screenshots, simulator sheets (loading/error/partial/NoNight), 200% text, Red Mode, reduced motion",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-02T10:08:11.576Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 7,
    "kind": "unrun-verify",
    "phase": "11",
    "file": "lib/features/forecast/presentation/forecast_screen.dart",
    "line": null,
    "description": "11-06 human-check not run: app simulator Forecast rows (Moon pill, --%), Red Mode, reduced motion, VoiceOver/TalkBack, keyboard focus and browser 200% text zoom on the Status Forecast cases",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-04T06:24:10.610Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 8,
    "kind": "stub",
    "phase": "15",
    "file": "lib/features/catalog/data/artifacts/catalogue_release_reader.dart",
    "line": null,
    "description": "Installed objects use one generic icon asset per CelestialType until the detail screen is rebuilt in Phase 18",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T16:42:04.261Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 9,
    "kind": "stub",
    "phase": "15",
    "file": "lib/features/catalog/presentation/providers/catalogue_recents_provider.dart",
    "line": null,
    "description": "catalogueRedirectTableProvider is an empty table until a published projection of the ID ledger supplies merges, splits and retirements; applyRedirects is tested but a no-op in production",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:08:48.360Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 10,
    "kind": "stub",
    "phase": "15",
    "file": "lib/features/catalog/presentation/providers/catalogue_recents_provider.dart",
    "line": null,
    "description": "catalogueProtectedIdsProvider protects no notes because no saved-object reference store exists yet; the note eviction rule is tested with a supplied set",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:08:48.485Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 11,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "scripts/test_catalogue_release.py",
    "line": null,
    "description": "RealSourceEvidence (15-03) skips until the owner stages the pinned OpenNGC files; no real source count is recorded",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:28:06.149Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 12,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "android/app/src/main/kotlin/com/astr/app/MainActivity.kt",
    "line": null,
    "description": "15-05: astr/catalogue_storage freeBytes (StatFs) not compiled or run; ./gradlew fails on this host (JDK 25) and no device was used. Verify on a device in Phase 20.",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:55:17.878Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 13,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "ios/Runner/AppDelegate.swift",
    "line": null,
    "description": "15-05: astr/catalogue_storage freeBytes handler only syntax-parsed (swiftc -parse); not type-checked against Flutter or run on a device. Verify in Phase 20.",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:55:17.992Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 14,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "lib/features/catalog/data/artifacts/catalogue_installer.dart",
    "line": null,
    "description": "15-05: a full volume is injected as ENOSPC at the write seam, never produced on a real disk; space margins are unmeasured proposals (Phase 20).",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:55:18.110Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 15,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "lib/features/catalog/data/artifacts/catalogue_release_reader.dart",
    "line": null,
    "description": "15-05: the reader's pack-dependency refusal and dependency-first pack placement have no test; the fixture release has one pack. Add a two-pack fixture when the builder supports it.",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:55:18.225Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 16,
    "kind": "deviation",
    "phase": "15",
    "file": "docs/catalogue-pack-format.md",
    "line": null,
    "description": "15-05: the pack-owned-index missingCoverage case is not applicable to format v1 (the alias index is a core file); documented under Pending expansion.",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T17:55:18.356Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 17,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "docs/catalogue-build-reproduction.md",
    "line": null,
    "description": "15-04: the publication rights guard has accepted a matrix-cleared source-built release only in tests with synthetic data; no real OpenNGC or bright-star release has reached it (needs the owner-staged pinned inputs from 15-03)",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T18:15:32.780Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 18,
    "kind": "stub",
    "phase": "15",
    "file": "lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart",
    "line": null,
    "description": "15-06: no production code produces a retained fetched, orbit or calculated payload or reads the query cache yet; the guarded write path is proven with real Hive in tests and the screens only drop memory copies on eviction. Producers arrive with Phase 16 models and Phase 18 search",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T18:30:38.414Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 19,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "docs/catalogue-spec.md",
    "line": null,
    "description": "15-06: owned-payload and query-response budgets (64 KiB, 128 KiB, 48 h, 4 entries, 32 x 24 KiB, 5 min, 50 candidates) are unmeasured proposals; no device run and no on-disk size after Hive compaction observed (Phase 20)",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T18:30:38.525Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 20,
    "kind": "unrun-verify",
    "phase": "15",
    "file": "test/features/catalog/data/owned_cache/catalogue_recents_test.dart",
    "line": null,
    "description": "15-06: neighbouring-store byte comparison uses stand-ins (a release directory and plain Hive boxes named for saved, pinned, weather, air and Sky Map stores) plus the real identity-notes container, not the real repositories",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-18T18:30:38.636Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 21,
    "kind": "deviation",
    "phase": "16",
    "file": "docs/data/natural-satellite-directory.json",
    "line": null,
    "description": "460 natural-satellite IDs are not lines of the owner-approved ID ledger; adopt them (reusing the stored IDs) before a release that lets a person save a moon",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-19T16:24:33.507Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 22,
    "kind": "unmet-truth",
    "phase": "16",
    "file": "lib/features/catalog/data/services/satellite_observing.dart",
    "line": null,
    "description": "No satellite element-age limit is measured, so every satellite position and pass is refused (D-10); low orbits also lack a verified WGS84 height source",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-19T17:24:01.734Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 23,
    "kind": "unmet-truth",
    "phase": "16",
    "file": "NOTICE",
    "line": null,
    "description": "CAT-07 audit blocked: NOTICE lacks the NASA/JPL Solar System Dynamics credit and the AIAA 2006-6753 SGP4 citation",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T06:35:06.444Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 24,
    "kind": "deviation",
    "phase": "16",
    "file": "macos/Podfile",
    "line": null,
    "description": "Xcode 27.2 rejects MACOSX_DEPLOYMENT_TARGET 10.15; 16-08 built with an environment override to 12.0, project files unchanged",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T06:35:06.553Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 25,
    "kind": "stub",
    "phase": "17",
    "file": "scripts/ephemeris/qualify_iss_orbit.py",
    "line": null,
    "description": "compare prints a fixed pending verdict until plan 17-07 feeds SGP4 states to the scoring rule",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T16:45:06.628Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 26,
    "kind": "deviation",
    "phase": "17",
    "file": "lib/features/catalog/data/repositories/catalog_repository_impl.dart",
    "line": null,
    "description": "17-02: the ISS Astr ID 3HMYRPXSJMQGP (NORAD 25544) is not a line of the owner-approved ID ledger; adopt it, reusing the stored ID, before release",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T17:18:02.262Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 27,
    "kind": "unrun-verify",
    "phase": "17",
    "file": "lib/features/catalog/presentation/screens/catalog_screen.dart",
    "line": null,
    "description": "17-02: Objects ISS lookup seen only in Flutter test-engine renders; owner review, device or simulator, Red Mode, large text, reduced motion and screen reader not run",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T17:18:02.371Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 28,
    "kind": "unrun-verify",
    "phase": "17",
    "file": "lib/core/providers/iss_observer_site_provider.dart",
    "line": null,
    "description": "17-03: ISS observer height and its offline retention not run on a device or simulator; no screen reads issObserverSiteProvider until 17-08",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T17:36:24.271Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 29,
    "kind": "deviation",
    "phase": "17",
    "file": "lib/core/providers/iss_observer_site_provider.dart",
    "line": null,
    "description": "17-03: no refusal for uncertain terrain or an observer above the ground; one elevation cannot show either; owner to accept the stated limits before release",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T17:36:24.388Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 30,
    "kind": "unrun-verify",
    "phase": "17",
    "file": "lib/features/catalog/data/services/iss_pass_visibility.dart",
    "line": null,
    "description": "17-05: ISS viewing intervals not run on a device or phone-timed (10-day prediction 107-171 ms on desktop, on the calling isolate); no person reviewed the Planets and the sky renders (tracer human-check)",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T18:28:17.295Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 31,
    "kind": "unmet-truth",
    "phase": "17",
    "file": "lib/features/catalog/data/services/iss_pass_visibility.dart",
    "line": null,
    "description": "17-05: shadow model (sphere, no atmosphere or flattening) and the twilight rule are unverified against any sighting; owner to review them, the card wording and the added Highest while viewing cell",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-20T18:28:17.402Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 32,
    "kind": "unrun-verify",
    "phase": "18",
    "file": "lib/features/catalog/presentation/screens/catalog_screen.dart",
    "line": null,
    "description": "18-01 human checks not run: Objects-to-detail transition, narrow and desktop text-field examples, group ordering and long alias wrapping, ISS handoff, Red Mode",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-25T15:23:21.269Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 33,
    "kind": "stub",
    "phase": "18",
    "file": "lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart",
    "line": null,
    "description": "Naked-eye verdict is not computed: the guidance cell reads --:-- with No naked-eye verdict yet until the shared observing-window verdict (18-11, 18-12) replaces CatalogueGuidanceState.verdictPending",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-25T21:05:10.604Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 34,
    "kind": "unrun-verify",
    "phase": "18",
    "file": "lib/features/catalog/presentation/screens/object_detail_screen.dart",
    "line": null,
    "description": "18-10 detail page: no device run, no TalkBack or VoiceOver pass, no lowest-device timing; fixture screenshots only",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-25T21:05:10.721Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 35,
    "kind": "deviation",
    "phase": "18",
    "file": "lib/features/catalog/presentation/providers/object_detail_notifier.dart",
    "line": null,
    "description": "18-10: comet and asteroid orbit position is not wired on the detail page; search candidates carry a designation, not the SBDB SPK ID an exact orbit needs",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-25T21:05:10.839Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 36,
    "kind": "skipped-test",
    "phase": "19",
    "file": "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart",
    "line": null,
    "description": "plus 10: every hour of the night is inside the retained weather window (finding 19-24-F1: the window ends at 00:00 of day plus 11, so the night of plus 10 loses its hours after midnight)",
    "status": "fixed",
    "reason": "",
    "recorded_at": "2026-12-28T12:56:00.049Z",
    "resolved_at": "2026-12-29T08:43:18.775Z",
    "milestone": "v1.1"
  },
  {
    "id": 37,
    "kind": "deviation",
    "phase": "19",
    "file": "lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart",
    "line": null,
    "description": "finding 19-24-F2: a Retry is offered beside the air-quality pill for a night beyond the provider's data (about plus 4), where it can never succeed",
    "status": "fixed",
    "reason": "",
    "recorded_at": "2026-12-28T12:56:00.166Z",
    "resolved_at": "2026-12-29T08:43:18.890Z",
    "milestone": "v1.1"
  }
]
````
