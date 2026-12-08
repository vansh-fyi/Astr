---
phase: quick-261107-vnt
plan: "01"
subsystem: zone-data
status: complete
gap_ids: [G-10-3]
requirements: [RUN-02, DOC-01, DOC-02]
tags: [zone, implicit-zone-1, worker, verdict, docs-parity]
provides:
  - "An absent zone-table cell resolves to implicit Zone 1 (ratio 0, 22.0 MPSAS) through the Worker source, RemoteZoneService, CachedZoneRepository, LightPollutionRepository, the verdict and the Home card"
  - "One zone rule stated in docs/runtime-contracts.md, cloudflare/README.md, PROJECT.md, offline.mdx and visibility-card.mdx"
key-files:
  modified:
    - cloudflare/worker.js
    - cloudflare/worker.test.js
    - lib/features/data_layer/services/remote_zone_service.dart
    - lib/features/data_layer/repositories/cached_zone_repository.dart
    - lib/features/data_layer/models/zone_unavailable.dart
    - lib/features/dashboard/data/repositories/light_pollution_repository.dart
    - lib/features/dashboard/presentation/providers/visibility_provider.dart
    - lib/features/dashboard/presentation/widgets/visibility_mini_card.dart
    - lib/features/forecast/domain/entities/daily_forecast.dart
    - lib/features/forecast/presentation/providers/forecast_provider.dart
    - docs/runtime-contracts.md
    - cloudflare/README.md
    - website/content/offline.mdx
    - website/content/components/visibility-card.mdx
    - .planning/PROJECT.md (edited, not committed)
decisions:
  - "Client accepts both Worker answers for an absent cell: 200 with implicit true (redeployed) and 404 whose body has reason missing_coverage and the requested cell's h3 (deployed today). Any other 404 is unavailable."
  - "A 200 with implicit true must be bortle 1, otherwise invalidResponse."
  - "ZoneFailureReason.missingCoverage removed: nothing needs it any more. The generic Availability.missingCoverage/confirmedAbsence handling in VisibilityState.guidanceFor stays because weather and catalogue envelopes share the enum."
actuals:
  tokens: 14000
  tasks: 3
  commits: 5
plan_head_before: 555bd9ffebaffd0d1d557cce60ffe85aa6e83be6
plan_head_after: d825501bad284ce67ce2b03fe9ae48bb5d8fceee
---

# Phase quick-261107-vnt Plan 01: Absent zone cell is implicit Zone 1 (G-10-3) Summary

**An absent cell in the zone table now resolves to Zone 1 (ratio 0, 22.0 MPSAS) from both the deployed Worker answer (404 missing_coverage) and the new source answer (200 implicit), while timeout, offline, 429, 5xx, other 404 shapes and malformed bodies stay unavailable and withhold the verdict with Retry.**

## What was done

1. **Documents first (Task 1).** Rewrote the Zone bullet, the Forecast rating bullet, "Zone failure semantics" and test-matrix row 4 in `docs/runtime-contracts.md`; the API row and the not-found paragraph in `cloudflare/README.md`; the Science line in `.planning/PROJECT.md`; the Retry/zone paragraph in `offline.mdx`; and the gallery example (now `Offline`), the DocNote and the `note` row in `visibility-card.mdx`. The verify grep of the plan passes. `light-pollution.mdx` and `zone-scale.mdx` needed no edit.
2. **Worker and client chain (Task 2, TDD).** Tests first (worker case turned red, then green). `handleZoneLookup` answers an absent cell with 200, bortle 1, ratio 0, sqm 22, requested h3, `implicit: true` and the same public Cache-Control (new `IMPLICIT_ZONE` const; D1 error still 500). `RemoteZoneService`: the implicit-true-to-missing-coverage branch is gone; a 404 is decoded and becomes Zone 1 only when `reason == missing_coverage` and `h3` equals the requested lowercase hex; every other 404 shape is `unavailable`. Zone 1 sqm comes from `AstrZoneScale.referenceSqm`. `CachedZoneRepository` lost its missing-coverage envelope and mappings; the Zone 1 payload flows through the normal fetch, validity check and Hive write. `LightPollutionRepository` lost the unreachable message branch.
3. **Verdict layers (Task 3, TDD).** Rewrote the sky-verdict, visibility-race and mini-card tests to the new rule; removed `Not covered` from `VisibilityMiniCard`; rewrote the `guidanceFor`, `ForecastZone`, `ForecastDayState` and `forecastZoneOf` comments.
4. **Parity.** Ran `261107-vnt-verify-website.sh`; source copies of the seven changed manifest files were synced and committed separately.

## Verification (printed results)

| Check | Result |
|---|---|
| `npm --prefix cloudflare test` | 18 passed (mocked D1 and R2 only) |
| `flutter test test/features/data_layer test/features/dashboard/data/repositories/light_pollution_repository_test.dart` | all passed (FFI-dependent h3 tests skipped as before) |
| `flutter test test/features/dashboard test/features/forecast` | 295 passed, 0 failed |
| `flutter analyze` on the touched directories | no error; 31 and 51 issues reported, none in a line this plan introduced (pre-existing infos/warnings such as `unawaited_futures` at `cached_zone_repository.dart` getZone, `strict_raw_type` in `open_meteo_weather_service.dart`) |
| grep denial pattern over `lib/features` | no match |
| Website script 1/8 tsc | passed |
| 2/8 lint | passed |
| 3/8 sync | ran; 7 copies updated |
| 4/8 sync --check | passed; `87 source copies match the repository` |
| 5/8 build (webpack) | passed |
| 6/8 build:turbo | passed |
| 7/8 check | passed |
| 8/8 check --http prod (local `next start`, port 3107) | passed, console and server log clean |
| Final line | `RESULT: all website gates passed.` No `next dev` was running, so no step was skipped. |

## Not done / explicit statements

- **Worker not deployed, deploy pending owner confirmation.** No `wrangler` command was run.
- **No production call was made** (no `/health`, `/stats`, `/zone` or any deployed URL). The only network use was the local `next start` on port 3107.
- **Device or simulator visual check not run.** That Home at 1 N 1 E now shows a verdict is proved by the verdict test and the client chain tests, not by a device run.
- Until the owner redeploys, the app relies on the 404 `missing_coverage` path; the 200 path is proven by tests only.

## Deviations from Plan

None that change behaviour. Small additions:

- **[Rule 2 - hardening]** A 200 with `implicit: true` must carry bortle 1, otherwise `invalidResponse` (tests added), so a tampered implicit answer cannot produce a non-Zone-1 zone.
- `RemoteZoneService` gained an optional `timeout` constructor parameter (default 10 s unchanged) so the timeout reason is testable without waiting 10 s.
- In `visibility_race_test.dart` the plan asked to replace the table row for missing coverage with an unsupported-request row; an unsupported-request row already existed, so the missing-coverage row was replaced by an `absent cell: the Zone 1 payload` row and a relabelled "generic missing-coverage envelope (shared enum)" row, which keeps the still-live generic branch covered. The shared `measured` fixture there became a zone 4 payload so it differs from the new `zoneOne` fixture.
- `ZoneFailureReason.missingCoverage` was removed (it became unused), as the plan allowed.

## Known Stubs

None.

## Threat Flags

None. T-vnt-01 (404 spoofing) is covered by nine rows of 404 shapes plus the requested-cell check; T-vnt-02 by the timeout, offline, 429, 5xx, malformed and verdict-withheld-with-Retry tests; T-vnt-03 by mocked D1 only.

## Commits (plan base 555bd9f)

- 077cd04 docs: runtime-contracts.md and cloudflare/README.md
- 16b3fa7 docs: offline.mdx and visibility-card.mdx (only this plan's hunks)
- 384f793 fix: Worker source and client chain, with tests
- 31a9662 fix: verdict, Home card and Forecast, with tests
- d825501 docs: seven source copies resynced

## Left unstaged / uncommitted (owner hunks and rules)

- `.planning/PROJECT.md`: my Science-line edit is in the working tree, uncommitted, inside the owner's large pending diff (and `.planning` is never staged by this plan).
- `website/content/components/visibility-card.mdx`: still modified in the tree by the owner's hunks (Zone pill and Bars rows, around lines 139-160); only my three hunks were committed (staged through a blob built from HEAD).
- `website/content/source/manifest.json` (owner's pending manifest change, not altered by the sync) and the deleted/untracked source copies (`glass_panel.dart`, `graph_theme.dart`, `altitude_graph.dart` and the like, `night_picker_sheet.dart`) were left alone.
- Other pre-dirty files untouched: `.gitignore`, `.planning/*`, `android/gradle/wrapper/gradle-wrapper.properties`, `docs/catalogue-spec.md`, `docs/next-steps.md`, `website/content/graphs.mdx`, the other component pages, `website/src/**`, `website/scripts/check-docs.mjs`.

## Self-Check: PASSED

- Commits 077cd04, 16b3fa7, 384f793, 31a9662, d825501 are ancestors of HEAD; `git rev-list --count 555bd9f..HEAD` = 5.
- Files created or edited exist; the SUMMARY is not committed, per the instructions.
