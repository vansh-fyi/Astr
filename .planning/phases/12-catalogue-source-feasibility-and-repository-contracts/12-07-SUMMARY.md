---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "07"
subsystem: catalogue-identity
tags: [dart, python, sealed-class, equatable, shared-vectors, provenance, capabilities, tdd]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-04 CatalogObject, VectorCatalogLookup and the shared identity vectors; plan 12-01 rights matrix with pinned OpenNGC row
provides:
  - "ObjectCapability, CapabilityAbsenceReason, ValidityLimit, sealed CapabilityStatus (CapabilitySupported, CapabilityUnsupported), ObjectCapabilities"
  - "SourceRecord.tryCreate and FieldPrecedence.tryCreate (non-assert validation)"
  - "CatalogObject carries capabilities, sources and fieldPrecedence"
  - "capability_profiles suite and per-object profile and source_records in docs/data/catalogue-identity-vectors.json, cross-checked against docs/data/catalogue-source-matrix.json"
affects: [12-13, 12-14, phase-15, phase-16, phase-18]

actuals:
  tokens: 10200
  tasks: 2
  commits: 3

plan_head_before: 7ce3b9a45ed297cd6d41b49117b14a94e1fcd906
plan_head_after: 1963b6fe4c6da28c6dd58cbb0514173836036087

tech-stack:
  added: []
  patterns:
    - "Validation by a tryCreate factory returning null, never by assert, so it survives release builds"
    - "One named capability profile table in the shared vectors read by Dart fixtures and a Python check, with enum name lists compared in both languages"
    - "Fixture source records compared with the rights-matrix row by release, per-file pin and normalised licence text"

key-files:
  created:
    - lib/features/catalog/domain/identity/capability.dart
    - lib/features/catalog/domain/identity/source_record.dart
    - test/features/catalog/domain/identity/capability_test.dart
    - test/features/catalog/domain/identity/source_record_test.dart
  modified:
    - lib/features/catalog/domain/identity/catalog_object.dart
    - test/features/catalog/domain/identity/identity_fixtures.dart
    - docs/data/catalogue-identity-vectors.json
    - scripts/catalogue_identity_check.py

key-decisions:
  - "ObjectCapabilities is a factory that throws AssertionError explicitly on a missing capability, so a missing capability is a construction error in release builds too"
  - "Source and precedence validation is tryCreate returning null; no licence or attribution check relies on assert"
  - "FieldPrecedence.winnerAmong returns the first available source, so precedence is executable and tested on the Vega declination disagreement"
  - "Source records carry a file name in the vectors so the Python check compares the sha256 with the matrix pin for that exact file"
  - "SourceRecord converts retrievedAt to UTC and normalises a blank url to null"

patterns-established:
  - "Capability profiles are illustrative contract cases labelled not scientific claims; real per-family models arrive in Phase 16"
  - "A fixture's attribution_ref must be a cleared rights-matrix id; candidate-not-adopted and live-only-uncleared rows are rejected"

requirements-completed: ["CAT-02"]

coverage:
  - id: D1
    description: "Typed capability set on every CatalogObject: five required capabilities, supported with a ValidityLimit or unsupported with a mandatory reason, exhaustive switch with no default arm"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/capability_test.dart#ObjectCapabilities"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D2
    description: "Capability profiles shared by Dart and Python, with enum name lists compared in both and every lookup object naming a defined profile, including the synthetic constellation fixture"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/capability_test.dart#shared vectors"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D3
    description: "SourceRecord.tryCreate rejects empty licence, attribution, release, upstream id and malformed hash; FieldPrecedence rejects empty or duplicated source lists"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/source_record_test.dart#SourceRecord.tryCreate"
        status: pass
      - kind: unit
        ref: "test/features/catalog/domain/identity/source_record_test.dart#FieldPrecedence"
        status: pass
    human_judgment: false
  - id: D4
    description: "Cleared OpenNGC fixture records (M31, M45) agree with the rights matrix by release, pinned SHA-256 and licence; uncleared or candidate sources are rejected as attribution"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/source_record_test.dart#CatalogObject provenance"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check && python3 scripts/catalogue_matrix_check.py --check"
        status: pass
    human_judgment: false
  - id: D5
    description: "The five capability names and seven absence reasons are the right vocabulary for later phases (position, riseSet, orbit, photometry, observingWindow)"
    verification: []
    human_judgment: true
    rationale: "The plan's capability list follows docs/catalogue-spec.md section 9, which names brightness estimate; whether photometry is the right name for it, and whether satellites need a separate capability, is an owner judgement for Phase 16."

duration: 4 min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 07: Capabilities and provenance Summary

**Every CatalogObject now carries five reasoned capabilities and licence-bearing source records, validated in Dart without asserts and replayed in Python against the cleared OpenNGC row of the rights matrix.**

## Performance

- **Duration:** 4 min
- **Started:** 2026-12-07T03:33:29Z
- **Completed:** 2026-12-07T03:37:48Z (code; SUMMARY follows)
- **Tasks:** 2 (1 tracer, 1 TDD)
- **Files:** 4 created, 4 modified

## Accomplishments

- `ObjectCapabilities` requires all five of `position`, `riseSet`, `orbit`, `photometry`, `observingWindow`; each is `CapabilitySupported(ValidityLimit)` or `CapabilityUnsupported` with a mandatory `CapabilityAbsenceReason`. A `switch` over the sealed `CapabilityStatus` with no default arm compiles. No legacy ephemeris key is carried (`grep -c -i ephemerisId` is 0 across the identity directory).
- `capability_profiles` in the vectors defines `fixed_direction`, `fixed_direction_centre_point` and `identity_only`, labelled illustrative. Dart builds objects from it and Python validates it; both compare the capability and absence-reason name lists, so an enum rename in one language fails the other.
- `SourceRecord.tryCreate` returns null for an empty licence, attribution, release or upstream id and for any hash that is not 64 lowercase hex characters. `FieldPrecedence.tryCreate` rejects empty fields, empty or duplicated source lists and `winnerAmong` resolves the Vega seed versus SQLite declination example.
- M31 (NGC0224, NGC.csv) and M45 (Mel022, addendum.csv) carry OpenNGC `v20260501` records with the pinned SHA-256 values and `CC-BY-SA-4.0`. The Python check compares release, per-file pin and normalised licence text with the matrix row and rejects candidate or uncleared rows as attribution. A one-character change to the M31 hash was detected (exit non-zero), and swapping the attribution to `at-hyg` was detected.
- `lib/core/data/data_envelope.dart` is unchanged.

## Task Commits

1. **Task 1: Tracer, capability profile becomes ObjectCapabilities on a CatalogObject and is read in Python** - `434adab` (feat)
2. **Task 2: SourceRecord and FieldPrecedence (TDD)** - RED `f987426` (test), GREEN `1963b6f` (feat)

No REFACTOR commit. **Plan metadata:** not committed (`commit_docs` is false; recorded as skipped (commit_docs disabled)).

## TDD Notes

- **Task 2 RED:** the tests, the vectors, the fixture builder and compiling skeleton types (no validation, `winnerAmong` returning null) were committed first. Nine target tests failed on their planned assertions, for example `Expected: null Actual: SourceRecord:<...>` for the empty licence, blank licence, empty attribution, empty release, empty upstream id and bad hash cases, `Expected: true Actual: <false>` for the UTC conversion, `Expected: null Actual: FieldPrecedence:<FieldPrecedence(dec, [])>` for the list rules and `Expected: <38.784> Actual: <null>` for the Vega winner. The tests for round-trip, M31/M45 pins and unmodifiable lists passed at RED because the skeleton stores the fields. Semantic assessment: valid RED on the validation behaviour the production class owns.
- The first RED attempt failed to compile (`winnerAmong` missing from the skeleton); that was an invalid RED and was fixed by adding the method before the RED commit.
- `gsd_run check tdd-red-evidence` was not run: Flutter's default reporter is not a supported report format and `workflow.tdd_mode` is false. The evidence is the observed console output.
- Tracer gate: auto mode off, `human_verify_mode` end-of-phase, automated-only verify; the tracer verify (identity tests, Python check, analyzer) was re-run green before expanding.

## Checks Actually Run

| Check | Result |
| --- | --- |
| `flutter test --no-pub test/features/catalog/domain/identity` | 100 passed (75 before this plan) |
| `flutter test --no-pub test/features/catalog/` | 231 passed (206 before this plan) |
| `python3 scripts/catalogue_identity_check.py --check` | `ok   identity vectors (object_ids, aliases, limits, lookup, capabilities, source_records)` |
| `python3 scripts/catalogue_matrix_check.py --check` | `ok   catalogue source matrix and rendered docs agree` |
| `python3 scripts/astr_catalogue_paths.py --check` | `ok   Python catalogue contracts and corruption checks` |
| `flutter analyze lib/features/catalog/domain/identity test/features/catalog/domain/identity` | No issues found |
| `flutter analyze lib/features/catalog/domain test/features/catalog/domain` | 6 pre-existing infos in `entities/celestial_object.dart`, `graph_point.dart`, `time_range.dart`; none in this plan's files |
| Mutation: M31 sha256 changed by one character (scratch copy) | Python check raised AssertionError (non-zero exit) |
| Mutation: M31 attribution_ref set to `at-hyg` (in memory) | rejected as candidate-not-adopted |
| `git diff --check 7ce3b9a..HEAD` | clean |
| `git diff` on `lib/core/data/data_envelope.dart` | empty |
| `grep -c -i ephemerisId` over `lib/features/catalog/domain/identity` | 0 in every file |
| `grep "assert"` in `source_record.dart` | only a doc comment saying validation is not assert based |

Affected spec pages (updated later, not here): `docs/catalogue-spec.md` sections 4 and 9 and `docs/runtime-contracts.md` in plan 12-13; mirrors for these Dart files in plan 12-14 only where a page quotes them. No UI or React component is affected. No `.planning` or root `CLAUDE.md` file was staged.

## Decisions Made

- `ObjectCapabilities` throws an `AssertionError` from a factory instead of using an initializer `assert`, so the missing-capability error holds in release builds (T-12-20), while still satisfying the plan's `throwsAssertionError` test.
- `FieldPrecedence` gained `winnerAmong` so precedence is behaviour, not only data; the Vega values are used only as the documented disagreement example.
- Vector source records carry a `file` name so the sha256 is compared with the pin of that exact file, not any pin of the row.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Synthetic constellation fixture id was not a valid ObjectId**
- **Found during:** Task 1
- **Issue:** The plan names the fixture `1FXT0000CON01`, but `O` is not in the canonical Crockford alphabet used by `ObjectId` and the Python parser, so the id would be rejected by `ObjectId.parse` and by `check_lookup`.
- **Fix:** Used `1FXT0000CNS01` (hosted, `1FXT` prefix, valid alphabet). Name and profile are as planned.
- **Files modified:** `docs/data/catalogue-identity-vectors.json`, `test/features/catalog/domain/identity/capability_test.dart`
- **Committed in:** `434adab`

**2. [Rule 2 - Missing critical] Extra strictness in the Python check and vectors**
- **Found during:** Tasks 1 and 2
- **Issue:** The plan's checks would let a capability rename drift between languages and would compare the hash with any matrix pin.
- **Fix:** Added `capabilities` and `absence_reasons` name lists to the vectors (compared in both languages), required a constellation fixture to be labelled synthetic, and added a `file` field so the pin comparison is per file.
- **Files modified:** `docs/data/catalogue-identity-vectors.json`, `scripts/catalogue_identity_check.py`, tests
- **Committed in:** `434adab`, `f987426`, `1963b6f`

**3. [Rule 1 - Lint] Analyzer findings in new code**
- **Found during:** Task 2
- **Issue:** `unnecessary_lambdas` in a test and `comment_references` for an unimported `Provenance` doc reference.
- **Fix:** Used a tearoff and backticks instead of a bracket reference.
- **Committed in:** `f987426`, `1963b6f`

---

**Total deviations:** 3 auto-fixed (1 bug, 1 missing critical, 1 lint)
**Impact on plan:** The fixture id differs from the plan text by two characters; everything else is stricter than planned. No scope creep.

## Issues Encountered

- The plan's analyzer command over `lib/features/catalog/domain` still reports the 6 pre-existing infos noted in plan 12-04; they are outside this plan's files.
- The first RED run did not compile because the skeleton lacked `winnerAmong`; fixed before the RED commit so the committed RED is valid.

## Known Stubs

None. The RED skeleton validation was replaced in the GREEN commit.

## Threat Flags

None. No network access, endpoint, auth path or schema at a trust boundary was added. T-12-19 (licence or attribution stripped) is mitigated by non-assert `tryCreate` checks plus the Python matrix cross-check that rejects candidate and uncleared sources. T-12-20 (capability silent or without reason) is mitigated by the mandatory reason, the five-key requirement and the Python profile check.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plans 12-13 and 12-14 can document and mirror `capability.dart`, `source_record.dart` and the extended `CatalogObject`.
- Reviewer to confirm coverage item D5: the capability vocabulary (especially `photometry` for the spec's "brightness estimate") before Phase 16 models build on it.

## Self-Check: PASSED

All four created files and four modified files exist; commits `434adab`, `f987426`, `1963b6f` are ancestors of HEAD; `git rev-list --count 7ce3b9a..HEAD` is 3; tests, Python checks and analyzer pass.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-07*
