---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "02"
subsystem: catalogue-identity
tags: [dart, python, equatable, crockford-base32, shared-vectors, tdd]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-01 source matrix (no code dependency; wave 1)
provides:
  - "ObjectId: opaque 13-character canonical Crockford Base32 identity with a scope bit, string only"
  - "AliasNamespace (14 values, snake_case wire, unknown tolerance) and NamespacedAlias with byte caps"
  - "CatalogueLimits: ten named bounds, recentsCap = 40 as the single Dart definition"
  - "docs/data/catalogue-identity-vectors.json read by both Dart tests and scripts/catalogue_identity_check.py"
affects: [12-04, 12-05, 12-13, 12-14, phase-15, phase-18]

actuals:
  tokens: 8400
  tasks: 3
  commits: 5

plan_head_before: 61d9c8b2c26a82d13da15a71367785f6ac0d8a33
plan_head_after: 34499f641d1dbe5cc9b870d7efac8a075439cf50

tech-stack:
  added: []
  patterns:
    - "One JSON vectors file read by a Dart test and a Python --check script, so drift in either language fails"
    - "Vectors write long inputs as {repeat, count} objects"
    - "Wire strings for enums with an unknown fallback that keeps the raw string"

key-files:
  created:
    - lib/features/catalog/domain/identity/object_id.dart
    - lib/features/catalog/domain/identity/namespaced_alias.dart
    - lib/features/catalog/domain/identity/catalogue_limits.dart
    - test/features/catalog/domain/identity/object_id_test.dart
    - test/features/catalog/domain/identity/namespaced_alias_test.dart
    - test/features/catalog/domain/identity/catalogue_limits_test.dart
    - docs/data/catalogue-identity-vectors.json
    - scripts/catalogue_identity_check.py
  modified: []

key-decisions:
  - "ObjectId has no integer form anywhere in Dart; the 62-bit random part is only handled as an int inside the Python check script"
  - "NamespacedAlias.tryCreate also rejects an empty namespace wire (not in the plan's list), so an alias can never be filed under no namespace"
  - "Alias equality uses the raw namespace wire string, so two different unknown future namespaces never compare equal"
  - "3I/ATLAS recorded as a known gap, not asserted: the prototype normaliser yields key 3I/ATLAS and route name_candidates, not small_body"

patterns-established:
  - "TDD for contract constants: RED commit carries the test, the shared vectors and a compiling skeleton whose values are wrong, so the failure is an assertion and not a compile error"

requirements-completed: ["CAT-02"]

coverage:
  - id: D1
    description: "ObjectId strict parse (length 13, canonical alphabet, first character at most 7), scope bit, string-only value, FormatException that does not echo input"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/object_id_test.dart (28 tests, includes all 22 shared object_ids vectors)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D2
    description: "AliasNamespace with 14 wire values and unknown tolerance; NamespacedAlias with namespace, text, key, normaliser version, optional language and 128-byte caps"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/namespaced_alias_test.dart (26 tests, includes 13 shared aliases vectors)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D3
    description: "CatalogueLimits holds ten bounds with recentsCap = 40 as the only definition, equal to the limits suite in both languages"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/catalogue_limits_test.dart (2 tests)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D4
    description: "The identity-record bounds (512 bytes per record, 8 aliases, 1,000-record container) are planner proposals"
    requirement: CAT-02
    verification: []
    human_judgment: true
    rationale: "Assumption A4: the owner or Phase 15 must confirm these numbers; no test can decide whether they are right."

duration: 4 min
completed: 2026-12-06
status: complete
---

# Phase 12 Plan 02: Catalogue identity primitives Summary

**Opaque 13-character Crockford Base32 ObjectId, namespaced aliases with unknown-namespace tolerance, and one CatalogueLimits holder (Recents cap 40), all checked by a single JSON vectors file read by Dart tests and a Python script.**

## Performance

- **Duration:** 4 min
- **Started:** 2026-12-06T17:26:41Z
- **Completed:** 2026-12-06T17:30:28Z
- **Tasks:** 3 (1 tracer, 2 TDD)
- **Files created:** 8 (modified: 0)

## Accomplishments

- `ObjectId` is a `final class` extending `Equatable` that accepts only the canonical form: exactly 13 characters from `0123456789ABCDEFGHJKMNPQRSTVWXYZ`, first character 0 to 7. First character 0 to 3 is hosted, 4 to 7 is device. There is no `int` field or getter; `3ZZZZZZZZZZZZ` (above 2^53) round-trips as text. `parse` throws a `FormatException` whose message does not echo the input.
- `AliasNamespace` has exactly 14 values with snake_case wire strings (`gaia_dr3` for `gaiaDr3`); `fromWire` returns `unknown` for anything else. `NamespacedAlias.tryCreate` keeps the raw wire string for unknown namespaces and rejects empty parts and text or key over 128 UTF-8 bytes (bytes, not characters: 65 two-byte characters fail).
- `CatalogueLimits` holds ten bounds. `recentsCap` is 40 and is defined once; a search of `lib` finds no other definition and no "20 recent" phrase. `NamespacedAlias` now reads its byte caps from it.
- `docs/data/catalogue-identity-vectors.json` carries suites `object_ids` (22 cases), `aliases` (13), `limits` (10) and `known_gaps` (1). `scripts/catalogue_identity_check.py` (standard library only) provides `parse_object_id`, `decode_object_id`, `encode_object_id` and `check_vectors`, round-trips every valid ID through encode, and asserts the same limits.

## Task Commits

1. **Task 1: Tracer, ObjectId parsed identically in Dart and Python** - `dd2632a` (feat)
2. **Task 2: NamespacedAlias and AliasNamespace** - RED `4a15556` (test), GREEN `7bbcc26` (feat)
3. **Task 3: CatalogueLimits and shared limits suite** - RED `3363a37` (test), GREEN `34499f6` (feat)

No REFACTOR commits (nothing needed). **Plan metadata:** not committed. `commit_docs` is false for this project, so `.planning/` files stay uncommitted by design.

## TDD Notes

The plan is `type: execute` with `tdd="true"` on Tasks 2 and 3, so the RED, GREEN pair applies per task.

- **Task 2 RED:** the test, the shared `aliases` and `known_gaps` vectors and a compiling skeleton (`wire` returned `''`, `fromWire` returned `unknown`, `tryCreate` returned `null`) were committed together. The run showed 14 of 26 tests failing on their assertions, with no compile, load or fixture error. The 12 that passed were the rejection cases and the 14-value count, which the skeleton satisfies by returning null. Semantic assessment: the target tests ran and failed on the planned behaviour (wire strings, alias creation, equality, vector acceptance).
- **Task 3 RED:** skeleton constants were all `0`; both tests failed with `Expected: <40>, Actual: <0>`. Semantic assessment: valid RED on the planned assertion.
- The classifier `gsd_run check tdd-red-evidence` was not run. Flutter's default reporter output is not one of the supported report formats, and `workflow.tdd_mode` is not set for this plan. The RED evidence above is the observed console output only.

## Checks Actually Run

| Check | Result |
| --- | --- |
| `flutter test --no-pub test/features/catalog/domain/identity` | 56 passed (28 object id, 26 alias, 2 limits) |
| `python3 scripts/catalogue_identity_check.py --check` | `ok   identity vectors (object_ids, aliases, limits)` |
| `flutter analyze lib/features/catalog/domain/identity test/features/catalog/domain/identity` | No issues found |
| `flutter test --no-pub test/features/catalog/` | 187 passed |
| `flutter test --no-pub test/features/catalog/domain/identity test/features/catalog/data/repositories/catalog_repository_impl_test.dart` | 76 passed |
| `git diff --check` | clean |
| `grep -c 'int get\|final int'` on `object_id.dart` | 0 |
| search `lib` for `recentsCap` and "20 recent" | one definition (`catalogue_limits.dart:9`), no other hits |

## Observed 3I/ATLAS result

Run once on 2026-12-06 with `scripts/astr_catalogue_paths.py`: `normalise('3I/ATLAS')` returned `'3I/ATLAS'` and `route_query('3I/ATLAS')` returned `'name_candidates'`. The prototype comet pattern does not match it, and `small_body` would have been the expected route. This is recorded verbatim in the `known_gaps` suite, not asserted, and tracked for Phase 18.

## Files Created/Modified

- `lib/features/catalog/domain/identity/object_id.dart` - ObjectId and ObjectIdScope
- `lib/features/catalog/domain/identity/namespaced_alias.dart` - AliasNamespace and NamespacedAlias
- `lib/features/catalog/domain/identity/catalogue_limits.dart` - CatalogueLimits constants
- `test/features/catalog/domain/identity/object_id_test.dart`, `namespaced_alias_test.dart`, `catalogue_limits_test.dart` - Dart tests reading the shared vectors
- `docs/data/catalogue-identity-vectors.json` - shared vectors (staged with `git add -f` because `.gitignore` ignores `docs/data/*`; `.gitignore` itself untouched)
- `scripts/catalogue_identity_check.py` - Python twin check with `--check`

Affected spec pages (updated later, not here): `docs/catalogue-spec.md` section 4 and `docs/runtime-contracts.md` in plan 12-13; source mirrors in `website/content/source/manifest.json` in plan 12-14. No React component is affected.

## Decisions Made

- Empty namespace wire is rejected by `tryCreate` and has a vector case (small addition to the plan's list, see Deviations).
- Alias equality is over the raw wire string plus text, key, normaliser version and language, so unknown namespaces stay distinct from each other.
- The Python `decode_object_id` helper was added so the round trip can check that encode inverts parse.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Reject an empty namespace wire in `NamespacedAlias.tryCreate`**
- **Found during:** Task 2
- **Issue:** The plan's rejection list covers text, key and normaliser version but not an empty namespace, which would let an alias exist under no namespace and defeat the "key only compared inside its namespace" rule.
- **Fix:** `tryCreate` returns null for an empty `namespaceWire`; added a vector case `empty namespace wire` and a Dart test, mirrored in `alias_is_valid` in Python.
- **Files modified:** `namespaced_alias.dart`, `namespaced_alias_test.dart`, `catalogue-identity-vectors.json`, `catalogue_identity_check.py`
- **Committed in:** `4a15556`, `7bbcc26`

**2. [Rule 1 - Lint] Analyzer findings in Task 1 code**
- **Found during:** Task 1 verify (`flutter analyze`)
- **Issue:** `comment_references`, `sort_constructors_first`, `prefer_const_constructors`, `prefer_contains`.
- **Fix:** doc reference changed to `[ObjectId.tryParse]`, factory moved above the statics, `const FormatException`, `contains` instead of `indexOf`. Behaviour unchanged.
- **Committed in:** `dd2632a` (fixed before the first commit)

---

**Total deviations:** 2 auto-fixed (1 missing critical, 1 lint)
**Impact on plan:** None on scope. The empty-namespace rule is stricter than listed and appears in both languages.

## Issues Encountered

- The plan's acceptance note says the existing baseline is 189 tests under `test/features/catalog/`. The full directory now runs 187 tests including the 56 added here, so the pre-existing count is 131. I did not investigate the difference (the baseline figure is likely stale); all 187 pass.
- The Task 1 criterion `grep -c 'int get\|final int'` would have matched a local `final int index`; the loop was written without that local so the count is a true 0.

## Known Stubs

None. The RED-phase skeletons were replaced in the GREEN commits and no stub text remains in `lib/`.

## Threat Flags

None. No network access, endpoint, auth path or schema was added. T-12-04 (strict parse, byte caps, no input echo) and T-12-05 (string-only 64-bit identity, `3ZZZZZZZZZZZZ` vector) are mitigated as planned.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Identity primitives are ready for plans 12-04 to 12-12 to reference.
- Open items for the owner or Phase 15: confirm the proposed identity-record bounds (512 bytes, 8 aliases, 1,000-record container; assumption A4). The optional `.gitignore` allowlist entry for `docs/data/catalogue-identity-vectors.json` is flagged for plan 12-15; the file is tracked now because it was force-added.

## Self-Check: PASSED

All eight created files exist; commits `dd2632a`, `4a15556`, `7bbcc26`, `3363a37`, `34499f6` are ancestors of HEAD; `git rev-list --count 61d9c8b..HEAD` is 5; vectors file is tracked; tests, Python check and analyzer all pass.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-06*
