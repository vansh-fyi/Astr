---
phase: "12"
slug: "catalogue-source-feasibility-and-repository-contracts"
# status lifecycle: draft (seeded by plan-phase) → validated (set by validate-phase §6)
status: draft
nyquist_compliant: false
wave_0_complete: false
created: "2026-12-06"
---

# Phase 12 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution. Seeded from `12-RESEARCH.md` § Validation Architecture; task IDs assigned by plan-phase (15 plans, 8 waves). Task ID format: `12-<plan>-T<task>`.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | `flutter_test` (Flutter 3.35.1) + Python scripts + website `check-docs.mjs` |
| **Config file** | `pubspec.yaml`, `analysis_options.yaml`, `website/package.json` |
| **Quick run command** | `flutter test --no-pub test/features/catalog/domain test/features/catalog/data` |
| **Full suite command** | `flutter test` ; `flutter analyze <changed lib/test/scripts/integration_test paths>` (never bare `flutter analyze`) ; `python3 scripts/catalogue_matrix_check.py --check && python3 scripts/catalogue_identity_check.py --check && python3 scripts/catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl && python3 scripts/catalogue_capacity_check.py --check` ; `python3 scripts/astr_catalogue_paths.py --check && dart run scripts/astr_catalogue_paths.dart` ; `node website/scripts/sync-source.mjs --check` ; `(cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` |
| **Estimated runtime** | ~120 seconds quick; several minutes full |

---

## Sampling Rate

- **After every task commit:** closest `flutter test --no-pub <files>` plus `flutter analyze <changed paths>`; matching Python script for data/doc tasks; `git diff --check`
- **After every plan wave:** all catalogue tests, `python3 scripts/catalogue_matrix_check.py --check`, `python3 scripts/catalogue_identity_check.py --check`, `python3 scripts/astr_catalogue_paths.py --check`, `dart run scripts/astr_catalogue_paths.dart`, `node website/scripts/sync-source.mjs --check`
- **Before `/gsd-verify-work`:** full suite and website chain green; unrun checks reported as not run
- **Max feedback latency:** 180 seconds

---

## Per-Task Verification Map

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 12-01-T1, 12-01-T2, 12-01-T3 | 01 | 1 | CAT-01 (SC1) | T-12-01 provenance relabelling | no `cleared*` row without licence+release+attribution; candidates never `adopted`; every family x mode cell filled | script | `python3 scripts/catalogue_matrix_check.py --check` | ❌ W0 (created by 12-01-T1) | ⬜ pending |
| 12-01-T1, 12-01-T3, 12-13-T2 | 01, 13 | 1, 6 | CAT-01 (SC1) | T-12-02, T-12-33 | doc tables equal matrix JSON; forbidden-claims scan (no D0-complete or zero-cost-guarantee claim) | script | `python3 scripts/catalogue_matrix_check.py --write-docs && python3 scripts/catalogue_matrix_check.py --check` | ❌ W0 | ⬜ pending |
| 12-06-T1, 12-06-T2, 12-09-T1, 12-11-T1 | 06, 09, 11 | 2, 3, 4 | CAT-01 (SC2) | T-12-16 emulator figures, T-12-17 read amplification | physical-device results only; budget arithmetic ≤ 5 GB incl. retained releases; state not-measured when owner defers | script | `python3 scripts/catalogue_capacity_check.py --check && python3 scripts/catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json --allow-missing && python3 scripts/catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json` | ❌ W0 (data needs owner run; absent file is state not-measured) | ⬜ pending |
| 12-09-T1, 12-11-T2 | 09, 11 | 3, 4 | CAT-01 (SC2) | T-12-27, T-12-32 | bucket gate state computed from fields, never typed; at most 50 range reads | script | `python3 scripts/catalogue_capacity_check.py --bucket-gate docs/data/catalogue-bucket-gate.json` | ❌ W0 (owner values) | ⬜ pending |
| 12-03-T1, 12-03-T2, 12-03-T3 | 03 | 1 | CAT-01 (SC2) | T-12-06, T-12-07, T-12-08 | prototype core reproducible (13,371 objects, 652 Dup, 10 NonEx); pinned hashes; output never under assets/; inputs owner-staged and no network request (comment-filtered count of network imports is 0); passes with the optional bright-star file present (included) or absent (recorded not included) | script | `python3 scripts/catalogue_core_probe.py --check --inputs "${ASTR_D0_INPUTS:-/tmp/astr-d0}"` | ❌ W0 | ⬜ pending |
| 12-04-T1, 12-04-T2, 12-04-T3 | 04 | 2 | CAT-02 (SC3) | T-12-09, T-12-10 outage shown as absence; ambiguity as identity | `CatalogLookup` exhaustive; outage never NotFound; incomplete scope never confirmed miss | unit | `flutter test --no-pub test/features/catalog/domain/identity/catalog_lookup_test.dart` | ❌ W0 | ⬜ pending |
| 12-10-T1, 12-10-T2 | 10 | 4 | CAT-02 (SC3) | T-12-24 | adapter maps every `Availability` x `FailureReason`; seed miss -> NotFound(incomplete) | unit | `flutter test --no-pub test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart` | ❌ W0 | ⬜ pending |
| 12-08-T1 | 08 | 4 | CAT-02 (SC3) | T-12-21 redirect cycle DoS | merge/split/retire; cycle + depth cap (8 ok, 9 fail) → unavailable | unit | `flutter test --no-pub test/features/catalog/domain/identity/identity_redirects_test.dart` | ❌ W0 | ⬜ pending |
| 12-02-T1, 12-08-T3 | 02, 08 | 1, 4 | CAT-02 (SC3) | T-12-04 crafted route param | `ObjectId` codec round trip, bad charset rejected; device mint web-safe | unit | `flutter test --no-pub test/features/catalog/domain/identity/object_id_test.dart` | ❌ W0 | ⬜ pending |
| 12-05-T1, 12-05-T3 | 05 | 2 | CAT-02 (SC3) | T-12-12, T-12-13 | ledger append-only, hash chained, disjoint from fixtures; committed only after owner approval | script | `python3 scripts/catalogue_id_ledger.py --check --ledger docs/data/catalogue-id-ledger.jsonl` | ❌ W0 (ledger exists only after owner decision) | ⬜ pending |
| 12-10-T3 | 10 | 4 | CAT-02 (SC3) | T-12-25, T-12-26 | all 32 seed IDs, 7 SQLite rows, CelestialBody names map to one canonical ID; generated table equals ledger | unit | `flutter test --no-pub test/features/catalog/data/legacy/legacy_id_table_test.dart` | ❌ W0 | ⬜ pending |
| 12-12-T2 | 12 | 5 | CAT-02 (SC3) | T-12-30 | saved-reference migration preserves metadata; spy store proves locations and prefs untouched | unit | `flutter test --no-pub test/features/catalog/data/legacy/legacy_reference_migrator_test.dart` | ❌ W0 | ⬜ pending |
| 12-12-T1 | 12 | 5 | CAT-02 (SC3) | T-12-29 crafted route param | canonical ID and legacy slug both reach the seed object; unknown ID is missing coverage | unit | `flutter test --no-pub test/features/catalog/data/legacy/legacy_route_id_test.dart test/app/router` | ❌ W0 | ⬜ pending |
| 12-08-T2 | 08 | 4 | CAT-02 (SC3) | T-12-22, T-12-23 oversize record | identity record ≤ 512 B, oversize rejected, redirect-aware read | unit | `flutter test --no-pub test/features/catalog/domain/identity/identity_record_test.dart` | ❌ W0 | ⬜ pending |
| 12-07-T1, 12-07-T2 | 07 | 3 | CAT-02 (SC3, SC4) | T-12-19, T-12-20 | capabilities carry reasons; source records need licence and attribution and agree with the rights matrix | unit + script | `flutter test --no-pub test/features/catalog/domain/identity && python3 scripts/catalogue_identity_check.py --check` | ❌ W0 | ⬜ pending |
| 12-02-T1..T3, 12-04-T3, 12-07, 12-08 | 02, 04, 07, 08 | 1-4 | CAT-02 (SC4) | — | Dart and Python read the same identity vectors | unit + script | `flutter test --no-pub test/features/catalog/domain/identity` and `python3 scripts/catalogue_identity_check.py --check` | ❌ W0 | ⬜ pending |
| 12-12-T1, 12-14-T1, 12-14-T2, 12-14-T3 | 12, 14 | 5, 7 | CAT-02 (SC4) | T-12-35, T-12-36 | website mirror byte-equal; page tables equal the matrix; page builds | script | `node website/scripts/sync-source.mjs --check` and `python3 scripts/catalogue_matrix_check.py --check-mdx` and the website chain | ✅ tool / ❌ new manifest entries (12-14-T1) | ⬜ pending |
| 12-13-T1, 12-13-T3 | 13 | 6 | CAT-02 (D-16) | T-12-34 | no stale 20-cap statement remains | grep | `! grep -rn -i -E "twenty-one|at most 20|20-object" docs .planning/ROADMAP.md .planning/REQUIREMENTS.md website/content --include=*.md --include=*.mdx` | ✅ command only | ⬜ pending |
| 12-15-T1 | 15 | 8 | CAT-01, CAT-02 | T-12-37 | every phase check run and recorded; unrun checks listed as not run; no staged .planning path | mixed | commands of 12-15-T1 | ✅ | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

Tracer-first plans create these inside each plan's first task; there is no separate Wave 0 plan.

- [ ] `test/features/catalog/domain/identity/*_test.dart`, `test/features/catalog/data/legacy/*_test.dart` — SC3 (plans 02, 04, 07, 08, 10, 12)
- [ ] `docs/data/catalogue-identity-vectors.json` plus `scripts/catalogue_identity_check.py` — SC4 (plan 02 creates, 04, 07, 08 extend)
- [ ] `docs/data/catalogue-source-matrix.json` and `scripts/catalogue_matrix_check.py` — SC1 (plan 01)
- [ ] `scripts/catalogue_capacity_check.py`, `docs/data/catalogue-budget-model.json`, `docs/data/catalogue-bucket-gate.json`, probe harness `integration_test/catalogue_capacity_probe_test.dart`, `integration_test` SDK dev dependency — SC2 (plans 06, 09)
- [ ] `scripts/catalogue_core_probe.py` prototype core build (prototype-labelled; reads owner-staged inputs, makes no network request) — SC2 (plan 03)
- [ ] `scripts/catalogue_id_ledger.py`, `docs/data/catalogue-id-ledger.jsonl`, `docs/data/catalogue-id-decisions.json` — SC3 (plan 05, owner decision gate)
- [ ] Manifest entries and `catalogue-paths.mdx` sections for new quoted files — SC4 (plan 14)

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Named-phone measurements (real iOS + Android + low-end class) | CAT-01 / D-05 | Needs owner's physical devices; emulator figures are invalid; deferral keeps the gate open | Plan 12-11 Task 1: owner runs the probe harness in profile/release, results validated by `catalogue_capacity_check.py --measurements`; "not measured" if no low-end device |
| Cloudflare steps O1–O5 (r2.dev vs custom domain, bucket usage, kill-switch rehearsal) | CAT-01 / D-06 | Owner's account; production calls cost-gated | Plan 12-11 Task 2 following `docs/catalogue-owner-gates.md` (derived operation counts); deferral keeps the gate open |
| Sending source requests | CAT-01 / D-03 | Must come from owner's identity; Claude sends nothing | Plan 12-11 Task 3: owner sends drafts in `docs/catalogue-source-questions.md`, reports sent/unsent |
| Staging third-party inputs for the prototype core (`NGC.csv`, `addendum.csv` required; `bright-stars.csv` optional) | CAT-01 / D-03, D-07 | Owner rule: Claude contacts no data provider, so the owner runs the read-only commands | Commands are printed by `python3 scripts/catalogue_core_probe.py --help` and repeated in `docs/catalogue-owner-gates.md` section "Prototype core inputs (owner-run)"; plan 12-03 Task 1 has a precondition that halts if the OpenNGC files are missing; an absent bright-star file is recorded as `bright_stars` not included, never substituted |
| Genesis ID ledger and scope-model approval | CAT-02 / D-08 | One-way decision | Plan 12-05 Task 2 (`checkpoint:decision`, blocking-human) before any ID is committed |
| Website page visual review (desktop, narrow, 200% text) | CAT-02 (SC4) | Visual inspection | Plan 12-14 Task 3 `<human-check>` |
| React/TypeScript applicability | ROADMAP boundary | Owner decision | Recorded default "not applicable, shared JSON vectors"; pending owner confirmation (plan 12-14, plan 12-15 handoff) |

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 180s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
