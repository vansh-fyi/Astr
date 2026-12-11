---
phase: "13"
slug: "air-quality-in-sky-state-and-atmospherics"
# status lifecycle: draft (seeded by plan-phase) → validated (set by validate-phase §6)
# audit-milestone §5.5 distinguishes NOT-VALIDATED (draft) from PARTIAL (validated + nyquist_compliant: false) (#2117)
status: draft
nyquist_compliant: false
wave_0_complete: false
created: "2026-12-08"
---

# Phase 13 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | `flutter_test` (+ `mocktail`/`mockito`), Python `unittest`, website `npm run check` and TS vector assertions |
| **Config file** | `pubspec.yaml` (Dart); `scripts/test_astr_sky.py` (Python); `website/scripts/check-docs.mjs` and `website/src/lib/sky-vectors.ts` (TypeScript) |
| **Quick run command** | `python3 scripts/test_astr_sky.py && flutter test --no-pub test/core/utils/astr_sky_model_test.dart test/features/dashboard/domain/logic/sky_verdict_test.dart` |
| **Full suite command** | `flutter test` and `cd website && npm run sync && npm run check && npx tsc --noEmit && npm run lint && npm run build` |
| **Estimated runtime** | Quick ~60 seconds; full suite several minutes |

Routine tests use recorded fixtures only, never the live Open-Meteo API or the project Worker.

---

## Sampling Rate

- **After every task commit:** Run the quick run command plus the one new test file the task touched.
- **After every plan wave:** `flutter test test/core test/features/dashboard`, `python3 scripts/test_astr_sky.py`, `cd website && npm run check`.
- **Before `/gsd-verify-work`:** Full `flutter test`, `flutter analyze` on the changed directories only, website sync/check/tsc/lint/build, and visual review of badge/readout screenshots; record any step not run as not run.
- **Max feedback latency:** 120 seconds for the quick run.

---

## Per-Task Verification Map

Plans 01 to 11 (see `13-NN-PLAN.md`). Tests are authored inside the same tasks that create the code (the Wave 0 files below are created by the named task, tests first where the task is `tdd`). The band-table test moved: the single owner of the US AQI bands is `AstrAqiCategory` in the design system (plan 08), so its test is `test/core/design/astr_aqi_category_test.dart`, not a domain file.

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 13-01-01 | 01 | 1 | AIR-01, AIR-03 | T-13-01, T-13-03 | Tracer: recorded response to verdict; units `USAQI`/`""`; missing AOD counted as defaulted | tracer (offline fixture) | `flutter test --no-pub test/features/dashboard/domain/logic/aerosol_tracer_test.dart` | ❌ W0 (task 1) | ✅ green |
| 13-01-02 | 01 | 1 | AIR-03 | T-13-02 | Aerosol functions, IAC clear-sky check, haze cause, non-monotone moon row agree in Python and Dart | unit (vectors) | `python3 scripts/test_astr_sky.py`; `flutter test --no-pub test/core/utils/astr_sky_model_test.dart` | ⚠ partial (new keys) | ✅ green |
| 13-02-01 | 02 | 2 | AIR-01 | T-13-04 | Units, bounds, quarter-hour marks (:30/:45 zones), per-field nulls, hour cap, grid identity, Europe null-AOD fixture | unit (datasource, fixtures) | `flutter test --no-pub test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart` | ❌ W0 (task 1) | ✅ green |
| 13-02-02 | 02 | 2 | AIR-01 | T-13-05 | Provenance with pinned model; 400/429/5xx/timeout/offline mapped; nulls never zero | unit (repository impl) | `flutter test --no-pub test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart` | ❌ W0 (task 2) | ✅ green |
| 13-03-01 | 03 | 3 | AIR-02 | T-13-07, T-13-08, T-13-09 | One in-flight per place, backoff, window pruning, late-write ownership, corrupt entry isolation, stale label, no cross-place borrowing | unit (fake clock + source) | `flutter test --no-pub test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart` | ❌ W0 (task 1) | ✅ green |
| 13-03-02 | 03 | 3 | AIR-02 | T-13-07 | New place pending same frame; unsupported hour no Retry; missing hour never borrowed; AQI and AOD independent | provider | `flutter test --no-pub test/features/dashboard/presentation/providers/air_quality_provider_test.dart` | ❌ W0 (task 2) | ✅ green |
| 13-04-01 | 04 | 4 | AIR-03 | T-13-10 | Verdict with measured vs defaulted AOD, partial count, moon-up/down, haze cause, zone unchanged, baseline shift recorded | unit | `flutter test --no-pub test/features/dashboard/domain/logic/sky_verdict_test.dart` | ✅ (cases to add) | ✅ green |
| 13-04-02 | 04 | 4 | AIR-03, AIR-02 | T-13-11 | Missing, pending or failed air quality never withholds or delays the verdict; partial availability | provider | `flutter test --no-pub test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart` | ✅ (cases to add) | ✅ green |
| 13-05-01 | 05 | 2 | AIR-03 | T-13-12 | TypeScript port passes the same vectors at build time | build-time vectors | `python3 scripts/test_astr_sky.py`; `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run check` | ⚠ partial | ✅ green |
| 13-05-02 | 05 | 2 | AIR-03 | T-13-13 | Derivation, baseline, citations, limits and display-only statement published with proposals marked | website build and check | `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` | ✅ | ✅ green |
| 13-06-01 | 06 | 5 | AIR-03 | T-13-15 | Synthesis spec and owner plan carry the model, baseline, defaults and limits | grep + reference | `python3 scripts/test_astr_sky.py`; `grep -c 'health index' docs/astr_sky_synthesis.md` | ✅ | ⬜ pending |
| 13-06-02 | 06 | 5 | AIR-01, AIR-02, AIR-05 | T-13-14 | Runtime contract and NOTICE attribution present | grep | `grep -c 'Air quality input (Phase 13)' docs/runtime-contracts.md`; `grep -c -E 'Copernicus|CAMS' NOTICE` | ✅ | ⬜ pending |
| 13-07-01 | 07 | 1 | AIR-04 | T-13-16, T-13-17 | Toned pill: tone 400 stroke, fill at Mag.m4, palette 50 text, quiet wins, tokens only | web typecheck and lint | `cd website && npx tsc --noEmit && npm run lint` | ✅ | ✅ green |
| 13-07-02 | 07 | 1 | AIR-05 | T-13-16 | Readout placeholder (opt-in) and list-row subtitle lines, defaults unchanged | web typecheck and lint | `cd website && npx tsc --noEmit && npm run lint` | ✅ | ✅ green |
| 13-07-03 | 07 | 1 | AIR-04, AIR-05 | T-13-16 | Pill, readout, list-row pages and playgrounds build and check | website build and check | `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` | ✅ | ✅ green |
| 13-08-01 | 08 | 2 | AIR-04 | T-13-18, T-13-20 | AQI foot, AstrAqiCategory (one band owner), AstrCloudAqi in React and Flutter source | web typecheck and lint | `cd website && npx tsc --noEmit && npm run lint` | ✅ | ✅ green |
| 13-08-02 | 08 | 2 | AIR-04 | T-13-19 | Cloud-bar and conditions-card pages preview every AQI state; playground generates both tabs | website build and check | `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` | ✅ | ✅ green |
| 13-08-03 | 08 | 2 | AIR-05 | T-13-20 | Hero data-state notes and haze preview | website build and check | `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` | ✅ | ✅ green |
| 13-09-01 | 09 | 3 | AIR-04, AIR-05 | T-13-21 | Byte mirror; readout placeholder and list-row lines tested | widget + mirror | `diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart`; `flutter test --no-pub test/core/design/astr_list_test.dart test/core/design/token_mirror_test.dart` | ✅ | ✅ green |
| 13-09-02 | 09 | 3 | AIR-04 | T-13-22 | Badge states, w233 at 200% text, spoken labels, red-mode meaning, band boundaries, contrast measured | widget | `flutter test --no-pub test/core/design/` | ❌ W0 (aqi category test) | ✅ green |
| 13-10-01 | 10 | 5 | AIR-04 | T-13-23 | Cloud foot from the keyed input in every state; independent of cloud state; Retry rules | widget | `flutter test --no-pub test/features/dashboard/presentation/widgets/air_quality_words_test.dart test/features/dashboard/presentation/widgets/conditions_card_test.dart` | ❌ W0 (words test) | ✅ green |
| 13-10-02 | 10 | 5 | AIR-05 | T-13-23, T-13-24, T-13-25 | AIR QUALITY and HAZE cells, statement, explanation and attribution rows; independent failures | widget | `flutter test --no-pub test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart` | ✅ (cases to add) | ✅ green |
| 13-10-03 | 10 | 5 | AIR-05 | T-13-10 | Hero haze cause and partial notes, never a Retry | widget | `flutter test --no-pub test/features/dashboard/presentation/widgets/home_sky_hero_test.dart` | ✅ (cases to add) | ✅ green |
| 13-11-01 | 11 | 6 | AIR-01..AIR-05 | T-13-27 | Weather-clouds air-quality section, manifest and synced copies match the repository | website build and check | `cd website && node scripts/sync-source.mjs && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` | ✅ | ✅ green |
| 13-11-02 | 11 | 6 | AIR-01..AIR-05 | T-13-26, T-13-28 | Full suite, analyze on changed directories, mirrors, website chain, evidence and proposal list reported honestly | full verification | `python3 scripts/test_astr_sky.py && diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart`; `flutter test --no-pub` | ✅ | ⬜ pending |

*Plan 11 run (2026-12-08): full `flutter test --no-pub` 2,297 passed, 12 skipped, 0 failed; `python3 scripts/test_astr_sky.py` 28 OK; both `diff -q` mirrors silent; website sync, tsc, lint, both builds, check and `check -- --http prod` all exit 0. Rows 13-06-01, 13-06-02 (grep commands) and 13-11-02 (analyze exits 1 on pre-existing infos; human review of proposals outstanding) were not marked.*

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky.*

---

## Wave 0 Requirements

Each file is created by the named task (tests authored with the code, per the plan's `tdd` tasks); none needs a separate scaffold plan.

- [ ] `test/fixtures/air_quality/cams_global_ok.json` (plan 01 task 1) and `test/fixtures/air_quality/response_shapes.json` (plan 02 task 1: Europe AOD-all-null, HTTP 400 body, independent nulls at the forecast edge, half-hour zone)
- [ ] `test/features/dashboard/domain/logic/aerosol_tracer_test.dart` (plan 01 task 1)
- [ ] `test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart` (plan 02 task 1)
- [ ] `test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart` (plan 02 task 2)
- [ ] `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart` (plan 03 task 1)
- [ ] `test/features/dashboard/presentation/providers/air_quality_provider_test.dart` (plan 03 task 2)
- [ ] `test/core/design/astr_aqi_category_test.dart` (plan 09 task 2; replaces the domain `us_aqi_category_test.dart`, because the one band owner is the design-system enum)
- [ ] New keys in `test/fixtures/astr_sky_model.vectors.json` with matching assertions in `scripts/test_astr_sky.py`, `test/core/utils/astr_sky_model_test.dart` (plan 01 task 2) and `website/src/lib/sky-vectors.ts` (plan 05 task 1)
- [ ] `test/features/dashboard/presentation/widgets/air_quality_words_test.dart` (plan 10 task 1) and the badge, readout and hero widget tests (plans 09 and 10)

No framework install is needed.

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Badge and readout visual review (layout, tint, red mode) | AIR-04, AIR-05 | Visual judgement against the website component page | Compare app screenshots with the website playground states; record result (plan 11 task 2 human-check) |
| Open-Meteo/CAMS refresh, retention, domain pin, AOD default, haze rule and tint proposals | AIR-02, AIR-03 | Owner confirmation of proposals (RESEARCH A1, A5, OQ1 to OQ4) | Owner confirms or edits each single constant listed in the plan 11 summary |
| Device and simulator accessibility, red mode | AIR-04, AIR-05 | Needs hardware | Record as not run unless a device is used |

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 120s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
