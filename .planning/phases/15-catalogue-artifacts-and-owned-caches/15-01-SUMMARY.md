---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "01"
subsystem: catalogue
tags: [catalogue, release-manifest, installer, riverpod, python-builder, shared-vectors]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: identity records, the genesis ID ledger, namespaced aliases, the lookup contract and the path vectors pattern
provides:
  - Python builder, verifier and local fake-bucket publisher for a catalogue release (synthetic fixture only)
  - Dart manifest decoder, hash-streaming staged installer with an atomic active pointer, and a bounded block reader
  - catalogRepositoryProvider and catalogLookupProvider serving installed objects ahead of the bundled seed
  - 50 shared manifest vectors, alias, path, canonical JSON and cursor vectors read by both languages
  - docs/catalogue-pack-format.md for the shipped v1 format
affects: [15-02, 15-03, 15-04, 15-05, 15-06, 15-07, phase-18-search]

plan_head_before: ecf9d70754fc15859daf3f7b589317aaef6cb80d
plan_head_after: 8745d480ad0e0483ad2f488d97a6f164da3c31b6

actuals:
  tokens: 52000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Immutable versioned release directory plus a pointer replaced last (bucket pointer.json and device active.json)"
    - "Keyed block files with a fence file; per-block SHA-256 checked before decode, no whole-catalogue decode"
    - "Shared hand-authored vector file read by Python and Dart (docs/data/catalogue-release-vectors.json)"
    - "Decorator composition: InstalledCatalogueRepository wraps the unchanged CatalogRepositoryImpl"

key-files:
  created:
    - scripts/catalogue_release.py
    - scripts/test_catalogue_release.py
    - lib/features/catalog/data/artifacts/catalogue_manifest.dart
    - lib/features/catalog/data/artifacts/catalogue_installer.dart
    - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
    - lib/features/catalog/presentation/providers/catalogue_artifacts_provider.dart
    - test/features/catalog/data/artifacts/catalogue_release_test.dart
    - docs/data/catalogue-release-vectors.json
    - docs/catalogue-pack-format.md
  modified:
    - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
    - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart

key-decisions:
  - "Installed data is served by a decorator over the existing repository, so catalog_repository_impl.dart is untouched and every non-canonical id still reaches the bundled seed exactly as before"
  - "alias-1 folds only ASCII and keeps legacy_* namespaces exact; Unicode folding is a named later normaliser because Dart ships no normalisation tables"
  - "Sort order for fences and keys is UTF-8 byte order in both languages, not Dart UTF-16 order"
  - "Optional packs are chosen at install time; installing a pack into an existing release is deferred to plan 05"
  - "A release is never presumed complete and no read path in this plan can produce confirmed absence"

requirements-completed: ["CAT-05"]

coverage:
  - id: D1
    description: "A Python-built fixture release publishes to a local fake bucket, installs through the production providers and reads back by canonical ID with its release, hash and install time"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#the Python release round-trips through the Dart manifest decoder and installer"
        status: pass
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#the production repository serves an installed object with its release"
        status: pass
    human_judgment: false
  - id: D2
    description: "An exact canonical name and a namespaced alias resolve a pack-only object through catalogLookupProvider, which serves detail with no seed match; a missing pack keeps the verified identity as partial"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#the production lookup provider resolves a pack-only object"
        status: pass
    human_judgment: false
  - id: D3
    description: "A missing, corrupt or incomplete install, a failed upgrade and first launch with nothing installed leave bundled detail usable and never become confirmed absence"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#a missing, corrupt or incomplete install leaves the bundled detail usable"
        status: pass
    human_judgment: false
  - id: D4
    description: "Python and Dart agree on manifest reason codes, alias keys, paths, canonical JSON and cursor tokens for the shared vectors"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#SharedVectors"
        status: pass
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#shared release vectors"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D5
    description: "docs/catalogue-pack-format.md describes only the shipped v1 format and names the pending expansion"
    verification: []
    human_judgment: true
    rationale: "Whether the page is accurate and complete prose is a reading judgment; its code claims were checked against the source by the author, not by a test."

duration: 13min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 01: Installed release and bounded detail read Summary

**A Python-built fixture catalogue release now round-trips through a local fake bucket, a hash-checked staged installer with an atomic active pointer, and the production repository and lookup providers, with 50 shared Python/Dart manifest vectors pinning agreement on versions, reasons, alias keys and cursors.**

## Performance

- **Duration:** 13 min
- **Started:** 2026-12-18T16:29Z
- **Completed:** 2026-12-18T16:43Z
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 9 created, 2 modified

## Accomplishments

- `scripts/catalogue_release.py` builds a deterministic synthetic release (core detail blocks with fences, a sorted alias index, one optional pack), verifies every length, hash and block, and publishes only into a directory carrying the fake-bucket marker, switching the pointer last. The fixture holds Sirius (a minted ledger identity the bundled seed also holds) and a pack-only object with a `1FXT` fixture ID the seed lacks.
- The Dart installer streams each file through SHA-256 into staging (refusing a stream longer than its declared length), renames staging into `catalogue/releases/<id>/` and writes `active.json` last via a same-directory temp file. Every failure before the last step leaves the previous pointer untouched.
- `CatalogueReleaseReader` checks the manifest against the pointer hash, every file length and fence hash, and probes the first core block on open; lookups then read one block each and verify its hash before decoding.
- `catalogRepositoryProvider` is now `InstalledCatalogueRepository` over the unchanged `CatalogRepositoryImpl`; `catalogLookupProvider` is `InstalledFirstCatalogLookup` ahead of `LegacyCatalogLookupAdapter`. Storage resolves through `getApplicationSupportDirectory` in production; a test overrides only that root and supplies a local byte source.
- 50 hand-authored manifest vectors plus alias, path, canonical JSON and cursor vectors are read by both languages, which return the same ordered reason codes.

## Task Commits

1. **Task 1 (tracer): build, install and read a release through the app composition** - `7714886` (feat)
2. **Task 2 (TDD) RED: shared vectors in both languages** - `9987010` (test)
3. **Task 2 (TDD) GREEN: manifest, alias, cursor agreement and the format document** - `8745d48` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

## Task 1 reporting: specification, implementation, mirrors, tests, evidence

| Category | Paths |
| --- | --- |
| Specification / API | `docs/catalogue-spec.md` sections 7 and 8; `docs/runtime-contracts.md` "Catalogue object detail"; `docs/catalogue-pack-format.md` (new); `ICatalogRepository.getObjectData`, `ICatalogLookup` |
| Implementation | `scripts/catalogue_release.py`; `lib/features/catalog/data/artifacts/catalogue_manifest.dart`, `catalogue_installer.dart`, `catalogue_release_reader.dart`; providers `catalogue_artifacts_provider.dart`, `catalog_repository_provider.dart`, `catalog_lookup_provider.dart` |
| Reference | `scripts/astr_catalogue_paths.py` (probe, deliberately not the domain normaliser), `scripts/catalogue_id_ledger.py` (canonical bytes, `1FXT` fixture prefix), `lib/core/engine/database/database_service_mobile.dart` (left independent) |
| Source mirrors | Not applicable: no website component or Flutter design-system file changed, so there is no `content/flutter` mirror to sync. |
| Tests | `scripts/test_catalogue_release.py` (29 tests), `test/features/catalog/data/artifacts/catalogue_release_test.dart` (26 tests) |
| Handoff evidence | Commands and results under Verification below |

Inapplicable categories: website docs and screenshots (no UI or website change in this plan); `docs/session-handoff.md` is not edited because the plan commits exclude `.planning` and handoff wording is owned by the orchestrator at phase close.

## TDD gate (Task 2)

- **RED:** `9987010`. Target `scripts.test_catalogue_release.SharedVectors.test_manifest_vectors` (and `test_alias_key_vectors`) failed on the planned assertions: the tracer validator returned `malformed` or accepted manifests the vectors refuse, and `legacy_*` alias keys were upper-cased. `gsd_run check tdd-red-evidence` returned `RED_EVIDENCE_OK` / `target_test_failed` (25 tests, 23 pass, 2 fail). Semantic assessment: the shared vectors loaded and the rest of the suite passed, so the failure is the intended missing behaviour, not a syntax, import or fixture fault. The Dart vectors failed the same way (`Expected: bad_release_id, Actual: malformed`; `Expected: sirius, Actual: SIRIUS`); Flutter's reporter has no supported evidence adapter, so only the Python record went through the classifier.
- **GREEN:** `8745d48`. All 29 Python and 26 Dart tests pass.
- **REFACTOR:** none.

## Verification

| Command | Result |
| --- | --- |
| `python3 -m unittest scripts/test_catalogue_release.py` | 29 tests, OK |
| `flutter test --no-pub test/features/catalog/data/artifacts` | 26 tests, all passed |
| `python3 scripts/catalogue_identity_check.py --check` | ok, identity vectors |
| `flutter test --no-pub test/features/catalog test/core/engine/database test/app` | 503 tests, all passed |
| `flutter test --no-pub test/features/astronomy/data/jpl_observing_ephemeris_test.dart` (a repository-provider consumer) | passed |
| `flutter analyze --no-pub lib/features/catalog test/features/catalog` | no errors; one pre-existing `unused_field` warning in `object_detail_notifier.dart`; infos only otherwise |

Not run, with reasons: website type check, lint, builds, consistency and screenshot checks (no website change); any real OpenNGC or bright-star build (the owner has not supplied the inputs and plan 03 owns adapters); any measurement on a named phone (owner-deferred); any call to the production Worker, R2 or D1 (forbidden for this phase).

## Decisions Made

See `key-decisions` above. Two worth stating: the pointer's manifest hash comes from the same bucket, so hashes prove a file is the one named, not who named it (a signature is pending); and an installed release id that already exists on disk is refused rather than repaired, which plan 05's candidate/confirmed pointer will refine.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Gitignored deliverables force-staged by explicit path**
- **Found during:** Task 2
- **Issue:** `docs/*` and `docs/data/*` are gitignored with an allowlist; `docs/data/catalogue-release-vectors.json` and `docs/catalogue-pack-format.md` are plan deliverables and not allowlisted. The repo already tracks other catalogue files the same way (for example `docs/data/catalogue-identity-vectors.json`).
- **Fix:** `git add -f` on exactly those two paths, following that precedent, rather than editing `.gitignore`.
- **Commit:** `9987010`, `8745d48`

**2. [Rule 2 - Missing critical] Builder refuses an oversized block**
- **Found during:** Task 2
- **Issue:** The reader caps blocks at 64 KiB but the builder did not, so a release could be written that the app would refuse to read.
- **Fix:** `encode_blocks` raises `block_too_large`; two unit tests cover it.
- **Commit:** `8745d48`

**3. [Rule 1 - Bug] Task 1 test expectation corrected**
- **Found during:** Task 1
- **Issue:** My corrupt-block test damaged a Sirius block but asserted on the pack object, which lives in a different file.
- **Fix:** The test now damages the core block for the seed-held identity and the pack's own block for the pack-only object.
- **Commit:** `7714886`

**Total deviations:** 3 (1 blocking, 1 missing-critical, 1 bug). **Impact:** none on scope.

### Plan-vs-instruction conflict (not a code deviation)

The plan's `<output>` says to keep the SUMMARY unstaged and `AGENTS.md` says never to stage `.planning`; the dispatch instructions require the SUMMARY to be committed and allow staging it. The SUMMARY alone was committed. `STATE.md`, `ROADMAP.md` and `WINDOWS.md` carry unrelated uncommitted owner edits, so they were updated in the working tree through the SDK but not staged or committed.

## Known Stubs

| File | Reason |
| --- | --- |
| `lib/features/catalog/data/artifacts/catalogue_release_reader.dart` (`_iconFor`) | One generic icon asset per `CelestialType` for installed objects until the detail screen is rebuilt on the real design (Phase 18). Recorded in `.planning/WINDOWS.md`. |

## Threat Flags

None. No network endpoint, auth path or schema at a trust boundary was added. The new file-access surface (staged install, pointer replace, ranged block reads) is covered by T-15-01 and T-15-02 and is path-validated, length-capped and hash-checked.

## Issues Encountered

None blocking. `flutter test` reporters have no RED-evidence adapter, so only the Python half of the RED evidence was machine-classified.

## Next Phase Readiness

Ready for plan 15-02 (route-visit recording and the Recents ledger, wave 1, independent) and plans 15-03 and 15-05 which build on this format. Plan 05 needs: low-disk accounting, process-kill recovery at each install step, candidate-versus-confirmed pointer states, and installing a pack into an existing release. Plan 03 needs: builder checkpoints and coverage reconciliation over real adapters.

## Self-Check: PASSED

All nine created files exist; commits `7714886`, `9987010` and `8745d48` are ancestors of HEAD; `check evaluation-scope --plan 15-01 --commits-only` resolved the plan's commits.
