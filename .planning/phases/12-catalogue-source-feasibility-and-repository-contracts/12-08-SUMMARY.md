---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "08"
subsystem: catalogue-identity
tags: [dart, python, sealed-class, redirects, identity-record, shared-vectors, tdd, tracer]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-04 ObjectId, ICatalogLookup, CatalogLookup variants and VectorCatalogLookup; plan 12-05 CatalogueLimits; plan 12-07 CatalogObject with capabilities and sources
provides:
  - "IdentityRedirect (MergedInto, SplitInto, Retired), IRedirectTable, IdentityRedirectResolver with an 8-hop cap and cycle detection"
  - "RedirectingCatalogLookup: an ICatalogLookup decorator that merges, splits (CatalogAmbiguous splitIdentity), retires and fails malformed chains as CatalogUnavailable(malformedResponse)"
  - "IdentityRecord (tryCreate, fromJson, toJson), IdentityRecordResolver and the IdentityRecordReadResult variants"
  - "ObjectId.mintDevice(Random) for scope-1 (device) IDs of live-only objects"
  - "redirects and identity_records suites in docs/data/catalogue-identity-vectors.json, replayed by scripts/catalogue_identity_check.py"
affects: [12-13, 12-14, phase-15, phase-16, phase-18]

actuals:
  tokens: 24500
  tasks: 3
  commits: 5

plan_head_before: 0a8a5d244d9aab94451c00f2b2780bde006865a9
plan_head_after: db4a8ad2437dc04404b2fbaa01a8844608dd87d3

tech-stack:
  added: []
  patterns:
    - "One decorator (RedirectingCatalogLookup) resolves every identity through the permanent redirects before any lookup path answers"
    - "Untrusted redirect table: visited-set cycle detection plus a hop cap read from CatalogueLimits.redirectMaxDepth, in Dart and in the Python replay"
    - "Strict fromJson that never repairs, lenient tryCreate that drops over-bound aliases; both end in one shared validation that does not rely on assert"
    - "Shared vector suites carry the expected size of a serialised record so two languages fail together if the serialisation drifts"

key-files:
  created:
    - lib/features/catalog/domain/identity/identity_redirects.dart
    - lib/features/catalog/domain/identity/identity_record.dart
    - test/features/catalog/domain/identity/identity_redirects_test.dart
    - test/features/catalog/domain/identity/identity_record_test.dart
  modified:
    - lib/features/catalog/domain/identity/object_id.dart
    - test/features/catalog/domain/identity/object_id_test.dart
    - test/features/catalog/domain/identity/identity_fixtures.dart
    - docs/data/catalogue-identity-vectors.json
    - scripts/catalogue_identity_check.py

key-decisions:
  - "Redirect hops count merge links only; a cycle is checked before the depth cap, so a short loop reports cycle and a long acyclic chain reports depthExceeded"
  - "A retired table entry whose object record is not retired is unavailable(malformedResponse), not trusted"
  - "IdentityRecordResolver.read takes an optional survivor record (used only when its ID is the merge target): its name and family win and its aliases come first, then the merged record's, up to the cap"
  - "fromJson never repairs: an over-bound alias, a duplicate alias or an alias list over 8 returns null, while tryCreate drops or caps"
  - "A record that is over 512 bytes is rejected whole rather than trimmed (as the plan states); the research alias-size bound only holds for typical alias lengths (see Issues Encountered)"

patterns-established:
  - "Device fixture IDs start 4FXT and hosted fixture IDs 1FXT; the Python replay checks FXT in positions 2-4"
  - "Provider-alias namespaces for live-only objects are a shared list in the vectors (sbdb, gaia_dr3, norad, satcat)"

requirements-completed: [CAT-02]

coverage:
  - id: D1
    description: "Merged, split, retired, cyclic and over-deep identities resolve to distinct safe outcomes through RedirectingCatalogLookup, and 8 hops pass while 9 fail"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/identity_redirects_test.dart"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check (redirects suite)"
        status: pass
    human_judgment: false
  - id: D2
    description: "IdentityRecord is a bounded five-key per-device note, redirect-aware on read, with a provider alias required for device-scope objects"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/identity_record_test.dart"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check (identity_records suite)"
        status: pass
    human_judgment: false
  - id: D3
    description: "ObjectId.mintDevice mints web-safe scope-1 IDs and never a hosted or fixture-prefixed ID"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/object_id_test.dart#ObjectId.mintDevice (two-scope model)"
        status: pass
    human_judgment: false
  - id: D4
    description: "The 512-byte cap and the 1,000-record container remain flagged proposals (A4) pending owner or Phase 15 confirmation"
    verification: []
    human_judgment: true
    rationale: "The numbers are product limits, not testable facts; an owner or Phase 15 confirmation is needed"

duration: 45min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 08: Identity redirects, identity record and device-scope minting Summary

**Permanent identity redirects (merge, split, retire, cycle and depth cap) behind one ICatalogLookup decorator, a bounded five-key per-device identity record with redirect-aware reads, and web-safe device-scope ObjectId minting, all replayed from shared vectors in Dart and Python.**

## Performance

- **Duration:** about 45 min (start time was not captured at spawn; estimated)
- **Completed:** 2026-12-07T03:55Z
- **Tasks:** 3 (1 tracer, 2 TDD)
- **Files modified:** 9 (4 created, 5 modified)

## Accomplishments

- Redirects: `IdentityRedirectResolver` follows `MergedInto` links with a visited-set cycle check and a hop cap taken from `CatalogueLimits.redirectMaxDepth`. `RedirectingCatalogLookup` answers a merge with the target, a split with `CatalogAmbiguous(splitIdentity)` (never one guessed target), a retirement with the object at status retired, and a cycle or overflow with `CatalogUnavailable(malformedResponse)`. `resolveAlias` follows the redirect of the id it resolved.
- Identity record: `IdentityRecord` serialises exactly `v, id, family, name, aliases` (each alias `ns` and `text`), bounded at 64-byte name, 48-byte alias, 8 aliases and 512 bytes, with no timestamp or physical field. A device-scope ID needs a provider alias (sbdb, gaia_dr3, norad or satcat). `IdentityRecordResolver` rewrites a merge (survivor aliases first), keeps a split, marks a retirement and returns unreadable for a malformed chain.
- Device IDs: `ObjectId.mintDevice(Random)` draws a first character 4-7 and twelve 5-bit characters (62 random bits, small integers only). It is the only minting function in `lib`.
- Shared vectors: new `redirects` suite (8 objects, 15 table links, 10 cases) and `identity_records` suite (19 create, 16 from-json and 8 read cases). The Python replay applies the same rules, and mutation checks (cap 9, record cap 600, widened provider list) each made it fail.
- Measured worst-case record: 410 bytes serialised (name of 25 bytes, 11 OpenNGC-style aliases cut to 8, longest alias 39 bytes), against the 512 cap. Printed by the test run.

## Task Commits

1. **Task 1: Tracer, redirects through RedirectingCatalogLookup, replayed in Python** - `89ba4bf` (feat)
2. **Task 2: IdentityRecord** - RED `dd5f915` (test), GREEN `0ae918c` (feat)
3. **Task 3: Device-scope ObjectId minting** - RED `ae84943` (test), GREEN `db4a8ad` (feat)

**Plan metadata:** not committed (`commit_docs` is false, so nothing under `.planning/` is committed).

## TDD Gate Compliance

- **Task 2 RED:** `flutter test test/features/catalog/domain/identity/identity_record_test.dart` ended `+23 -24: Some tests failed.` against a compile-only stub (null from `tryCreate` and `fromJson`, empty `toJson`, unreadable from `read`). Semantic assessment: every failure was an assertion on a planned behaviour (an expected record was null, expected JSON keys were absent, expected read outcomes were wrong); no failure was a compile, import or fixture error. The first RED run had one invalid failure (`bad_id_rejected` threw from `ObjectId.parse` before reaching `tryCreate`); the test helper was corrected to use `tryParse` and re-run before the RED commit. `workflow.tdd_mode` is false and the Dart report is not in the classifier's supported formats, so `gsd_run check tdd-red-evidence` was not run.
- **Task 2 GREEN:** same file `+49: All tests passed!` (two vector cases `json_duplicate_alias` and `json_empty_name` were added alongside).
- **Task 3 RED:** `+28 -4: Some tests failed.` against a stub returning `0000000000000`; the four new tests failed on scope, inequality and reproducibility assertions.
- **Task 3 GREEN:** `+32: All tests passed!`.
- No REFACTOR commit (none needed). The tracer (Task 1) is `type="tracer"`, not TDD, so it is one commit.

## Files Created/Modified

- `lib/features/catalog/domain/identity/identity_redirects.dart` - redirect types, resolver and `RedirectingCatalogLookup`
- `lib/features/catalog/domain/identity/identity_record.dart` - `IdentityRecord`, read results and `IdentityRecordResolver`
- `lib/features/catalog/domain/identity/object_id.dart` - `mintDevice`
- `test/features/catalog/domain/identity/identity_redirects_test.dart`, `identity_record_test.dart`, `object_id_test.dart` - tests
- `test/features/catalog/domain/identity/identity_fixtures.dart` - table-backed `IRedirectTable` and the redirects suite loader
- `docs/data/catalogue-identity-vectors.json` - `redirects` and `identity_records` suites (force-add not needed; file was already tracked)
- `scripts/catalogue_identity_check.py` - Python replay; success line now ends `redirects, identity_records`

## Decisions Made

See `key-decisions` above. The survivor parameter on `IdentityRecordResolver.read` is an addition to the plan's one-argument `read(IdentityRecord)`: the plan says to union "the merged object's" aliases, which needs the survivor's record from somewhere, and the redirect table alone cannot supply it. Calling `read(record)` with no survivor behaves as the plan describes.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Acceptance bound "below 300 bytes" is not reachable with the plan's own record shape**
- **Found during:** Task 2
- **Issue:** The research figure (252 bytes for 8 aliases) counts alias text only. The plan's `{ns, text}` shape adds about 26 bytes of overhead per alias, so a realistic 8-alias worst case measures 410 bytes. Eight 39-byte aliases with a 25-byte name measure 598 bytes and are rejected by the 512 cap.
- **Fix:** Kept the 512-byte cap as the enforced bound (the plan's must-have and threat T-12-23) and recorded the measured 410 bytes. The vectors include `worst_case_openngc` (size 410, max 512) and `eight_39_byte_aliases_rejected` (size 598) so the behaviour is explicit.
- **Files modified:** `docs/data/catalogue-identity-vectors.json`
- **Verification:** Dart test prints the size; Python asserts the same size.
- **Committed in:** `dd5f915`

**2. [Rule 3 - Blocking] Lint refused the two plan-mandated API shapes**
- **Found during:** Tasks 1 and 3
- **Issue:** `one_member_abstracts` on `IRedirectTable` and `prefer_constructors_over_static_methods` on `ObjectId.mintDevice`; the plan fixes both shapes and requires clean `flutter analyze`.
- **Fix:** Targeted `// ignore:` comments with a one-line reason; no behaviour change.
- **Files modified:** `identity_redirects.dart`, `object_id.dart`
- **Committed in:** `89ba4bf`, `db4a8ad`

---

**Total deviations:** 2 auto-fixed (1 Rule 1 bound correction, 1 Rule 3 lint). 
**Impact on plan:** None on scope. The first needs an owner glance because it shows the 512-byte cap rejects an object whose eight aliases are all near the longest OpenNGC alias.

## Issues Encountered

- Pre-existing, out of scope: `flutter analyze lib/features/catalog/domain test/features/catalog/domain` reports 6 `avoid_equals_and_hash_code_on_mutable_classes` infos in `entities/celestial_object.dart`, `graph_point.dart` and `time_range.dart` (not touched by this plan). The task-level analyze of the identity directories is clean.
- The first plan-verification `flutter analyze` over the whole `domain` tree therefore exits 1 for reasons unrelated to this plan.

## Known Stubs

None. `identity_record.dart` and `identity_redirects.dart` contain no placeholder values (a `grep -c DateTime` and `grep -c dynamic` on `identity_record.dart` both print 0).

## Threat Flags

None. No network, file or schema surface was added. T-12-21 (cycle and depth), T-12-22 (five fixed keys, unknown keys rejected, no timestamp) and T-12-23 (64/48/8/512 enforced by `tryCreate` and `fromJson` without `assert`) are mitigated and covered by tests.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plans 12-13 (runtime-contracts.md identity record and redirects) and 12-14 (mirrors and website page) can cite the vectors and the measured 410-byte worst case.
- Owner decision to flag in the docs: the 512-byte cap rejects a record with eight near-maximum aliases (598 bytes); either keep it and let callers choose which aliases to pass, or raise the cap or trim trailing aliases in Phase 15. The 1,000-record container cap stays a proposal (A4).
- Phase 15 owns the record container and eviction order.

## Self-Check: PASSED

- Files exist: identity_redirects.dart, identity_record.dart, the three test files, fixtures, vectors and script (checked with `[ -f ]`).
- Commits `89ba4bf`, `dd5f915`, `0ae918c`, `ae84943`, `db4a8ad` are ancestors of HEAD; `git rev-list --count` from the recorded base is 5.
- `flutter test --no-pub test/features/catalog/` ended `+301: All tests passed!`; `python3 scripts/catalogue_identity_check.py --check` printed `ok ... redirects, identity_records`; `flutter analyze lib/features/catalog/domain/identity test/features/catalog/domain/identity` printed `No issues found!`.
- Acceptance greps: `grep -c DateTime identity_record.dart` is 0; `grep -rn mintDevice lib` shows only the definition in `object_id.dart`; the object_id test asserts no device ID starts with `1FXT`.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-07*
