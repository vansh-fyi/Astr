---
phase: 16-per-family-observing-support
verified: 2026-12-20T09:51:44Z
status: passed
score: 28/28 must-haves verified (1 by override)
covered_files: [".gitignore", ".planning/phases/16-per-family-observing-support/16-01-PLAN.md", ".planning/phases/16-per-family-observing-support/16-01-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-02-PLAN.md", ".planning/phases/16-per-family-observing-support/16-02-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-03-PLAN.md", ".planning/phases/16-per-family-observing-support/16-03-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-04-PLAN.md", ".planning/phases/16-per-family-observing-support/16-04-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-05-PLAN.md", ".planning/phases/16-per-family-observing-support/16-05-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-06-PLAN.md", ".planning/phases/16-per-family-observing-support/16-06-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-07-PLAN.md", ".planning/phases/16-per-family-observing-support/16-07-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-08-PLAN.md", ".planning/phases/16-per-family-observing-support/16-08-SUMMARY.md", ".planning/phases/16-per-family-observing-support/16-09-PLAN.md", ".planning/phases/16-per-family-observing-support/16-09-SUMMARY.md", "NOTICE", "docs/astronomy-replacement.md", "docs/catalogue-d0-report.md", "docs/catalogue-source-questions.md", "docs/catalogue-spec.md", "docs/data/catalogue-source-matrix.json", "docs/data/natural-satellite-directory.json", "docs/data/observing-family-vectors.json", "docs/fixed-sky-qualification.md", "docs/natural-satellite-directory.md", "docs/observing-reference-inputs.md", "docs/orbit-provider-contracts.md", "docs/runtime-contracts.md", "docs/satellite-qualification.md", "docs/session-handoff.md", "docs/small-body-qualification.md", "integration_test/orbit_provider_native_smoke_test.dart", "lib/core/engine/ephemeris/fixed_sky_astrometry.dart", "lib/core/engine/ephemeris/sgp4_propagator.dart", "lib/core/engine/ephemeris/small_body_propagation.dart", "lib/core/engine/ephemeris/topocentric.dart", "lib/features/astronomy/data/jpl_astro_engine.dart", "lib/features/astronomy/data/jpl_observing_ephemeris.dart", "lib/features/astronomy/data/jpl_operation_coverage.dart", "lib/features/astronomy/domain/services/i_observing_ephemeris.dart", "lib/features/catalog/data/legacy/natural_satellite_data.dart", "lib/features/catalog/data/legacy/natural_satellite_lookup.dart", "lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart", "lib/features/catalog/data/owned_cache/catalogue_recents_store.dart", "lib/features/catalog/data/repositories/celestrak_orbit_client.dart", "lib/features/catalog/data/repositories/fixed_sky_seed_inputs.dart", "lib/features/catalog/data/repositories/orbit_provider_transport.dart", "lib/features/catalog/data/repositories/orbit_solution_repository.dart", "lib/features/catalog/data/repositories/sbdb_orbit_client.dart", "lib/features/catalog/data/services/catalogue_observing_impl.dart", "lib/features/catalog/data/services/satellite_observing.dart", "lib/features/catalog/data/services/small_body_observing.dart", "lib/features/catalog/data/services/visibility_service_impl.dart", "lib/features/catalog/domain/repositories/i_natural_satellite_directory.dart", "lib/features/catalog/domain/services/i_catalogue_observing.dart", "lib/features/catalog/presentation/providers/catalog_lookup_provider.dart", "lib/features/catalog/presentation/providers/catalogue_observing_provider.dart", "lib/features/catalog/presentation/providers/rise_set_provider.dart", "lib/hive/hive.dart", "scripts/ephemeris/check_observing_family_acceptance.py", "scripts/ephemeris/check_observing_reference_inputs.py", "scripts/ephemeris/generate_fixed_sky_reference.py", "scripts/ephemeris/generate_satellite_reference.py", "scripts/ephemeris/generate_small_body_reference.py", "scripts/natural_satellite_snapshot.py", "test/features/astronomy/data/fixed_sky_observing_test.dart", "test/features/catalog/data/artifacts/catalogue_release_test.dart", "test/features/catalog/data/repositories/orbit_provider_client_test.dart", "test/features/catalog/data/services/catalogue_orbit_integration_test.dart", "test/features/catalog/data/services/satellite_observing_test.dart", "test/features/catalog/data/services/small_body_observing_test.dart", "test/features/catalog/domain/identity/natural_satellite_observing_test.dart", "test/features/catalog/presentation/observing_family_example_test.dart", "test/fixtures/ephemeris/fixed_sky_sofa_reference.json", "test/fixtures/ephemeris/satellite_pass_reference.json", "test/fixtures/ephemeris/sgp4/README.md", "test/fixtures/ephemeris/sgp4/SGP4-VER.TLE", "test/fixtures/ephemeris/sgp4/tforverf.out", "test/fixtures/ephemeris/small_body_conics_reference.json", "website/content/accreditation.mdx", "website/content/catalogue-paths.mdx", "website/content/components/object-graph.mdx", "website/content/flutter/observing_family_example.dart", "website/content/planets-sky.mdx", "website/content/sky-science.mdx", "website/scripts/check-docs.mjs", "website/scripts/check-observing-families.mjs", "website/src/components/app/observing-family-example.tsx", "website/src/lib/astr-observing-family.ts", "website/src/mdx-components.tsx"]
covered_digest: "v3:sha256:af38e1ab0a7d8f415d995430acf467398b7d53b3eb116faa66dfa3a8078d15ea"
behavior_unverified: 0
overrides_applied: 1
overrides:
  - must_have: "Public artificial satellites compute independently validated position and passes within a published tolerance and element-age limit (CAT-07, D-06, D-07, D-10; 16-08 'both satellite branch evidence substantiate launch claims')"
    reason: "Satellite validation (element-age limit, calibration, low-orbit orbit source, WGS84 height source) is recorded as unfinished follow-up work. Phase 16 closes with this exception written down and CAT-07 stays unchecked. The product refuses every satellite position and pass until it is done. Scope is the satellite gap only."
    accepted_by: "project owner"
    accepted_at: "2026-12-20"
re_verification:
  previous_status: gaps_found
  previous_score: 25/28
  gaps_closed:
    - "Family, source and model provenance match what ships, and source adoption satisfies its gates (roadmap success criterion 4)"
    - "Time-dependent star references and stationary deep-sky centres have documented source, epoch, frame, time, site and supported operations (16-01)"
  gaps_remaining: []
  regressions: []
human_verification:
  - test: "Review the prohibition: Astr does not publish or proxy provider orbit payloads or derived live outputs (16-08, unverified-prohibition, human review recommended)."
    expected: "No provider payload or live-derived value is in the app bundle, website or public fixtures."
    why_human: "Judgment-tier prohibition. The verifier's verdict (appears to hold) is not authoritative."
  - test: "Review the prohibition: an unavailable target is never represented by another object's position (16-08, unverified-prohibition, human review recommended)."
    expected: "A moon, stale orbit or satellite shows --:-- and its reason, never another object's figures."
    why_human: "Judgment-tier prohibition. The verifier's verdict (appears to hold) is not authoritative."
  - test: "On a real device, open a listed star and M31, M42 or M45 and check rise, set and graph (16-01 D4)."
    expected: "Times and graph agree with each other for the selected site and date."
    why_human: "No simulator or device run was made."
  - test: "Look at Planets and the sky and Catalogue lookup at desktop and narrow widths, with red mode and keyboard use (16-07 D3)."
    expected: "Examples and tables read well; unavailable values read --:-- with one reason."
    why_human: "Visual and interaction quality."
---

# Phase 16: Per-family observing support Verification Report

**Phase Goal:** Complete launch-family computation capabilities with independent validity and accuracy evidence.
**Verified:** 2026-12-20T09:51:44Z, at `ab95ab3`
**Status:** human_needed
**Re-verification:** Yes, after gap closure

## Goal Achievement

The goal is met for every family except artificial satellites, which compute nothing in the product. That exception is accepted by the project owner as an override. It is not a pass of the satellite behaviour: the acceptance audit still exits 1 with both satellite branches blocked, and CAT-07 stays unchecked in REQUIREMENTS.md. The override was relayed to the verifier by the orchestrating session as an answer the owner gave directly on 2026-12-20; no time of day was recorded.

The other two earlier gaps are closed in the code. No other must-have failed.

### Observable Truths

| # | Truth (source) | Status | Evidence |
|---|---|---|---|
| 1 | Each family declares position/event capability and validity limits (SC1) | VERIFIED | Typed refusal causes, limits in code, `planets-sky.mdx` family table |
| 2 | Supported calculations pass pinned independent references (SC2) | VERIFIED | SOFA, CSPICE, Horizons, Vallado cases in the run below; SOFA fixture regenerated here from hashed inputs, all sections identical |
| 3 | No substitute identity or fabricated position; identity stays accessible (SC3) | VERIFIED | Moon, stale and decayed cases pass |
| 4 | Provenance matches what ships; source gates met (SC4) | VERIFIED | `NOTICE` now holds the NASA/JPL Solar System Dynamics credit, the AIAA 2006-6753 citation and the OpenNGC CC BY-SA 4.0 credit; ledger check passes |
| 5 | Satellites: validated position and passes, published tolerance and age limit (CAT-07, D-10) | PASSED (override) | Override: deferred follow-up work, accepted by project owner on 2026-12-20. `qualifiedElementAge` is still empty (`satellite_observing.dart:67`) |
| 6 | Listed stars' events and graph use one evaluator (D-11) | VERIFIED | Provider and visibility-service tests pass |
| 7 | Stars and deep-sky centres have documented sources (16-01) | VERIFIED | M31, M42, M45 match OpenNGC rows NGC0224, NGC1976, Mel022 in the hash-checked files; a test pins them; recorded in `fixed-sky-qualification.md` |
| 8 | Phase 11 regressions pass | VERIFIED | 1044 tests passed |
| 9 | Other planets' moons resolve as themselves, unsupported; Moon computes (D-01) | VERIFIED | `natural_satellite_observing_test.dart` |
| 10 | Installed v1 reader and seed routes preserved | VERIFIED | `catalogue_release_test.dart` |
| 11 | Small bodies within 0.5 degrees inside the window (D-02) | VERIFIED | Horizons comparison |
| 12 | Unqualified small-body input gives no position or rise/set (D-03) | VERIFIED | "limits fail closed" tests |
| 13 | Magnitude labelled estimate or unknown (D-05) | VERIFIED | photometry tests |
| 14 | SGP4 and SDP4 branches match reference cases (D-06, engine) | VERIFIED | Vallado and CSPICE/ERFA tests; product use is truth 5 |
| 15 | One geometric pass service, no visibility classing (D-07) | VERIFIED | `satellite_observing.dart`; refused in product |
| 16 | Decay and age expiry give distinct reasons (D-08) | VERIFIED | service tests |
| 17 | Bounded native SBDB and CelesTrak fetch (D-09) | VERIFIED | client tests with fake transport and clock |
| 18 | Redirect, mismatch, outage never prove absence or cause uncontrolled retries | VERIFIED | client and integration tests, including the WR-03 and WR-04 cases |
| 19 | Provider payloads are live-only; public fixtures only | VERIFIED | `check-observing-families.mjs` passed; no file under `data/reference-cache` is tracked |
| 20 | Lookup binds an identity without a visit or orbit bytes | VERIFIED | `catalogue_orbit_integration_test.dart` |
| 21 | Eligible retained solution reopens offline with its fetch date (D-04) | VERIFIED | same file, including the fast-clock case (WR-01) |
| 22 | Late or superseded work cannot write usable data | VERIFIED | "late completion" and superseded-lookup tests (WR-02) |
| 23 | React and Flutter examples, no new screens (D-11) | VERIFIED | widget tests, parity check |
| 24 | Unavailable reads `--:--` with one reason and keeps identity | VERIFIED | example tests |
| 25 | Native smoke evidence recorded under approval | VERIFIED (record only) | `docs/session-handoff.md`; not re-run, no live request made |
| 26 | Missing evidence stays an explicit blocker (16-08) | VERIFIED | audit self-test refuses 19 bad sets; `--check` exits 1 |
| 27 | Each restricted input has a use-specific decision (16-09) | VERIFIED | `--check-ledger` passed, 24 inputs |
| 28 | Moon identities come from a qualified directory (16-09) | VERIFIED | `natural_satellite_snapshot.py --check` passed, 460 moons |

**Score:** 28/28 (27 verified, 1 passed by override; 0 behaviour-unverified)

### Review warnings

WR-01 to WR-05 are fixed in the current code. WR-01 to WR-04 each have a named test that passed here; WR-05 is the `observingFamilyChecks()` call in `check-docs.mjs`. The fix report asks for a human look at WR-01 to WR-04; the tests exercise those behaviours, so it is not listed as a required item.

### Deferred Items

None under Step 9b. The satellite work is carried by the override above and by the open entries in `deferred-items.md` (element-age limit, matched orbit windows and low-orbit source, WGS84 height source). ROADMAP.md has no phase or backlog entry for it; add one when closing, or it has no scheduled owner.

### Advisory (New Scope, Unevidenced)

None.

### Required Artifacts and Key Links

All 30 declared artifacts pass `verify.artifacts`. Wiring was checked by import and test in the first pass; the files changed since stay wired and tested.

### Data-Flow Trace

| Artifact | Source | Status |
|---|---|---|
| Listed-star events and graph | Hipparcos records through `fixedSkySeedInput` | FLOWING |
| Deep-sky events and graph | OpenNGC centres in the object list | FLOWING |
| Orbit lookup | SBDB / CelesTrak bytes through the provider parsers | FLOWING (no screen) |
| Satellite position and passes | refused before computation | DISCONNECTED (covered by the override) |

### Behavioral Spot-Checks

| Check | Result |
|---|---|
| `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine` | 1044 passed |
| Acceptance audit `--self-test` / `--check` | exit 0 / exit 1 (2 of 10 families blocked, both satellite) |
| Ledger, source matrix, moon snapshot, mirror (127 copies) checks | exit 0 |
| `check-observing-families.mjs`, `npm run check` | exit 0 |
| `generate_fixed_sky_reference.py` to a temporary file | identical to the tracked fixture |

Not run: the rest of the Flutter suite, `flutter analyze`, website builds and `--http prod`, web and native builds, live providers. Tests ran with the owner's uncommitted `pubspec.yaml`, `catalogue_release_reader.dart` and icon files present.

### Probe Execution

No probes declared or found.

### Requirements Coverage

| Requirement | Plans | Status | Evidence |
|---|---|---|---|
| CAT-07 | all nine | NOT SATISFIED (accepted exception) | Satellite part unmet; stays Pending and unchecked |

No orphaned requirements.

### Anti-Patterns Found

No `TBD`, `FIXME`, `XXX`, `TODO`, `HACK` or `PLACEHOLDER` marker was added since the first verification.

### Human Verification Required

The four items in the frontmatter: two prohibitions, one device check, one visual review.

### Other Open Items (not must-have failures, not covered by the override)

| Item | Waits on |
|---|---|
| Many comets read unsupported (old epochs). The limit is declared and follows D-02/D-03, but 16-03 D5 leaves open whether this satisfies CAT-07 | Owner, before CAT-07 is ever checked |
| T-16-14 (medium): pass search and small-body daily loop run on the calling isolate | Code, before Phases 17/18 |
| Constellation label directions have no recorded source (disclosed; they are not deep-sky centres) | Later data work |
| No route lifts a CelesTrak stop | Owner |
| 460 moon IDs are not in the approved ID ledger | Owner, before moons can be saved |
| CelesTrak empty-answer texts and a live comet answer unverified | New live-check approval |
| macOS target 10.15 does not build with Xcode 27.2 | Owner (project file) |
| `input_recovery_provider_test.dart` depends on machine load | Code |

`NOTICE` still has one uncommitted owner hunk (constellation icons). The fingerprint covers the working-tree file, so discarding that hunk would mark this report stale.

---

_Verified: 2026-12-20T09:51:44Z_
_Verifier: Claude (gsd-verifier)_

## Owner sign-off, 2026-12-20

Status moved from human_needed to passed on the owner's answer "Accept 1-2, defer 3-4": the two prohibitions are accepted; the real-device check and the website red mode and keyboard check are deferred and were not run (16-UAT.md). CAT-07 stays unchecked.
