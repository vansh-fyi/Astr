---
phase: 12-catalogue-source-feasibility-and-repository-contracts
reviewed: 2026-12-07T00:00:00Z
depth: standard
files_reviewed: 61
files_reviewed_list:
  - docs/catalogue-d0-report.md
  - docs/catalogue-owner-gates.md
  - docs/catalogue-search-feasibility.md
  - docs/catalogue-source-questions.md
  - docs/catalogue-spec.md
  - docs/data/catalogue-bucket-gate.json
  - docs/data/catalogue-budget-model.json
  - docs/data/catalogue-core-probe.json
  - docs/data/catalogue-id-decisions.json
  - docs/data/catalogue-id-ledger.jsonl
  - docs/data/catalogue-identity-vectors.json
  - docs/data/catalogue-source-matrix.json
  - docs/next-steps.md
  - docs/runtime-contracts.md
  - docs/session-handoff.md
  - integration_test/catalogue_capacity_probe_test.dart
  - lib/app/router/app_router.dart
  - lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart
  - lib/features/catalog/data/legacy/legacy_id_table.dart
  - lib/features/catalog/data/legacy/legacy_id_table_data.dart
  - lib/features/catalog/data/legacy/legacy_reference_migrator.dart
  - lib/features/catalog/data/legacy/legacy_route_id.dart
  - lib/features/catalog/domain/identity/capability.dart
  - lib/features/catalog/domain/identity/catalog_lookup.dart
  - lib/features/catalog/domain/identity/catalog_object.dart
  - lib/features/catalog/domain/identity/catalogue_limits.dart
  - lib/features/catalog/domain/identity/identity_record.dart
  - lib/features/catalog/domain/identity/identity_redirects.dart
  - lib/features/catalog/domain/identity/namespaced_alias.dart
  - lib/features/catalog/domain/identity/object_id.dart
  - lib/features/catalog/domain/identity/saved_object_reference.dart
  - lib/features/catalog/domain/identity/source_record.dart
  - lib/features/catalog/domain/repositories/i_catalog_lookup.dart
  - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
  - pubspec.yaml
  - scripts/catalogue_capacity_check.py
  - scripts/catalogue_core_probe.py
  - scripts/catalogue_id_ledger.py
  - scripts/catalogue_identity_check.py
  - scripts/catalogue_matrix_check.py
  - test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart
  - test/features/catalog/data/legacy/legacy_id_table_test.dart
  - test/features/catalog/data/legacy/legacy_reference_migrator_test.dart
  - test/features/catalog/data/legacy/legacy_route_id_test.dart
  - test/features/catalog/domain/identity/capability_test.dart
  - test/features/catalog/domain/identity/catalog_lookup_test.dart
  - test/features/catalog/domain/identity/catalogue_limits_test.dart
  - test/features/catalog/domain/identity/identity_fixtures.dart
  - test/features/catalog/domain/identity/identity_record_test.dart
  - test/features/catalog/domain/identity/identity_redirects_test.dart
  - test/features/catalog/domain/identity/namespaced_alias_test.dart
  - test/features/catalog/domain/identity/object_id_test.dart
  - test/features/catalog/domain/identity/source_record_test.dart
  - test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart
  - test_driver/integration_test.dart
  - website/content/catalogue-paths.mdx
  - website/content/source/docs/data/catalogue-identity-vectors.json
  - website/content/source/docs/data/catalogue-source-matrix.json
  - website/content/source/lib/app/router/app_router.dart
  - website/content/source/lib/features/catalog/domain/identity/catalog_lookup.dart
  - website/content/source/manifest.json
findings:
  critical: 0
  warning: 11
  info: 5
  total: 16
status: issues_found
---

# Phase 12: Code Review Report

**Reviewed:** 2026-12-07
**Depth:** standard
**Files Reviewed:** 61
**Status:** issues_found

## Summary

Reviewed the identity contract (ObjectId, aliases, redirects, identity record, capabilities, source record), the legacy adapter, id table and reference migrator, the router change, the five Python validators and generators, the on-device probe, and the data files and website mirrors.

What was verified by running it: `flutter test test/features/catalog` passes (361 tests); `catalogue_identity_check.py --check`, `catalogue_matrix_check.py --check` and `--check-mdx`, `catalogue_id_ledger.py --check` and `--check-dart`, `catalogue_capacity_check.py --check`, `--budget` and `--bucket-gate`, and `catalogue_core_probe.py --check` all pass; the four website mirrors are byte-identical to their originals; the ledger head hash equals `ledger_head_sha256` in the decision record.

Traced and found sound: ObjectId strict parse and device mint bit layout, the 8-allowed/9-fail redirect depth boundary and cycle detection, Dart/Python parity of record validation, the migrator's keep-unresolvable behaviour, the router's `routeObjectKey` use (pass-through for anything that is not a strict canonical ID).

No blocker was found. The recurring theme is invariants that hold only in debug builds or only under default interpreter flags, and validators that do not check what their docstrings claim. These are the main defects.

## Warnings

### WR-01: Lookup-state invariants are `assert` only, so they vanish in profile and release builds

**File:** `lib/features/catalog/domain/identity/catalog_lookup.dart:43-44, 119-126` and `lib/features/catalog/domain/identity/identity_redirects.dart:37-38`
**Issue:** `CoverageScope` enforces "a typo-mode scope can never be complete" and "a complete scope names a release" with `assert`. `CatalogAmbiguous` enforces "at least two candidates" and "bare number needs two namespace choices" with `assert`. `SplitInto` enforces "at least two targets" with `assert`. The tests pin `AssertionError`, so they pass only because tests run with asserts on. In a release build (the only build that serves users) `CoverageScope(mode: typo, complete: true, ...)` is accepted and `CatalogNotFound.isConfirmedMiss` returns true for a fuzzy search, which is exactly the "fuzzy miss presented as proof of absence" the contract exists to prevent. The same codebase already recognises the problem: `ObjectCapabilities`, `IdentityRecord` and `SourceRecord` say "ordinary code, not assert, because asserts are stripped in release builds". `IdentityRecordResolver.read` forwards a 1-target `SplitInto` unchanged in release.
**Fix:** Keep the assert for fast feedback but make the value safe regardless. For example:
```dart
// CoverageScope: derive instead of trusting the caller.
bool get isProof => complete && mode != QueryMode.typo && sourceReleases.isNotEmpty;
// CatalogNotFound.isConfirmedMiss => scope.isProof && !scope.truncated;

// SplitInto / CatalogAmbiguous: make the check a thrown ArgumentError (or a tryCreate returning null)
if (targets.length < 2) throw ArgumentError.value(targets, 'targets', 'A split needs at least two targets');
```
Update the tests to expect the thrown error rather than `AssertionError`.

### WR-02: A retired redirect whose object has no record answers a plain miss

**File:** `lib/features/catalog/domain/identity/identity_redirects.dart:197-205`
**Issue:** For `RedirectRetired`, the decorator returns whatever the inner lookup says unless the inner answer is a `CatalogResolved` with a non-retired status. If the inner lookup has no record for the retired ID it returns `CatalogNotFound` (possibly with a complete scope, so `isConfirmedMiss` is true). The class comment and D-08 say retirement is "a stated fact, not a lookup miss" and a retired identity "answers its object with status retired". The Python replica (`redirect_answer`, `catalogue_identity_check.py:398-402`) has the same hole, so the vectors cannot catch it. A saved reference to a retired object whose record was pruned would be reported as "does not exist" with proof, instead of "retired by the source".
**Fix:** Treat anything other than a resolved retired record as malformed (or surface a retired answer from the table's own reason):
```dart
if (answer is CatalogResolved && answer.object.status == ObjectStatus.retired) return answer;
return CatalogUnavailable(FailureReason.malformedResponse,
    message: 'redirect table retires an identity with no retired record');
```
Mirror the change in `redirect_answer` and add a vector case where the retired ID has no fixture object.

### WR-03: Split targets bypass the redirects and the candidate carries the unresolved ID

**File:** `lib/features/catalog/domain/identity/identity_redirects.dart:221-236`
**Issue:** `_splitAnswer` calls `_inner.resolveId(target)` directly rather than `resolveId`, so a split target that has since been merged, split again or retired is not followed. A target that was merged into another object is reported with the stale ID, or dropped (inner miss), and a split whose targets are all stale becomes `CatalogUnavailable(malformedResponse)` although the table is well formed. Inner outages (`CatalogUnavailable(offline)`) for a target are also silently dropped, so a transient outage can shrink the candidate list to one and be reported as a malformed response.
**Fix:** Resolve each target through the decorator (`await resolveId(target)`), use `answer.object.id` for `CatalogCandidate.id`, and propagate an inner `CatalogUnavailable` instead of discarding it. Guard against recursion depth, since a split target can itself split.

### WR-04: Ledger check does not validate merge, split or retire lines

**File:** `scripts/catalogue_id_ledger.py:269-270`
**Issue:** For `merge`, `split` and `retire` the only check is that `id` and every `target` entry were minted. The check passes a `merge` with `target: []`, a `merge` with several targets, a self-merge (`target == [id]`), a `split` with one target, a `retire` with no reason, a merge loop (A to B, B to A), and a chain longer than `redirectMaxDepth`. The decision record and docs call the ledger irreplaceable and append-only and say the permanent redirect table is a projection of it, so a malformed redirect line committed here can never be removed and will surface as a runtime `RedirectInvalid` or an assert-stripped `SplitInto`. `--check` is also what `--commit-proposal` runs before copying a proposal over the ledger.
**Fix:** Add per-kind rules and a graph pass after the loop: merge needs exactly one target different from `id`; split needs at least two distinct targets none equal to `id`; retire needs empty `target` and a non-empty `reason`; an ID may carry at most one redirect line; build the merge graph and reject cycles and chains over `LIMITS["redirect_max_depth"]`. Add negative fixtures for each.

### WR-05: `ledger_head_sha256` is written but nothing ever verifies it

**File:** `scripts/catalogue_id_ledger.py:222-272, 461-471`; `docs/data/catalogue-id-decisions.json:5`
**Issue:** `--commit-proposal` records the hash of the last line in the decision file, but `--check`, `--check-dart` and the Dart tests never compare the ledger to it (grep finds only the writer). `--check` verifies the internal hash chain starting from `prev: ""`, so an attacker or a careless rewrite that re-chains the whole file (or regenerates it with fresh random IDs, `--propose` then `--commit-proposal` on an empty ledger path) passes every check; only the append-only prefix rule in `commit_proposal` guards it, and only at commit time. Today the recorded hash does equal the head (verified), so this is a missing control, not a current mismatch.
**Fix:** In `check_ledger`, when `DECISIONS_PATH` exists and the checked path is the repository ledger, assert `record["lines"] <= len(raw)` and that `sha256(raw[record["lines"] - 1])` equals `ledger_head_sha256`. That makes "ledger only grows" machine-checked after the genesis commit.

### WR-06: `existing_assignments` discards every kept ID on any parse error

**File:** `scripts/catalogue_id_ledger.py:178-189`
**Issue:** The docstring promises "a rerun never reshuffles IDs", but any `LedgerError`, `ValueError` or `KeyError` while reading the proposal file (a truncated final line, a blank line, a hand edit) returns `{}`. The next `--propose` then mints a completely new random ID set over the owner-reviewed proposal and prints only "wrote N proposal lines". The owner approves the table by ID, so silently replacing every ID undermines the approval step.
**Fix:** Let the error propagate (exit 1 with the message) or, at minimum, refuse to overwrite an existing, unreadable proposal: `if Path(out).exists() and not assignments: raise LedgerError("existing proposal is unreadable; move it aside")`.

### WR-07: Validators rely on bare `assert`, so `python -O` / `PYTHONOPTIMIZE` makes them pass vacuously

**File:** `scripts/catalogue_identity_check.py` (all `check_*` functions, e.g. 144, 78, 309); `scripts/catalogue_capacity_check.py:206, 242, 503, 525`
**Issue:** Verified: `python3 -O -c "import catalogue_identity_check as c; c.check_limits({'bogus':1})"` exits 0 and prints nothing, while without `-O` it raises "limits drifted". The identity check is the Dart/Python drift guard and the capacity fixtures are the proof that emulator and debug runs are rejected. Any CI image or wrapper that sets `PYTHONOPTIMIZE` (common in slim Docker images) turns both into a green no-op that still prints "ok   identity vectors ...". The project's own Dart code explicitly avoids this class of defect (see WR-01).
**Fix:** Replace `assert cond, msg` with a helper that always raises, for example `def require(cond, msg): if not cond: raise CheckFailure(msg)`, and have `__main__` catch `CheckFailure`, print `FAIL ...` and exit 1. A one-line guard at the top of each script is the minimum: `if not __debug__: sys.exit("FAIL: run without -O; checks use assert")`.

### WR-08: Matrix validator accepts cells that contradict their sources

**File:** `scripts/catalogue_matrix_check.py:164-180`
**Issue:** Cell checks are limited to vocabulary membership, "cleared cell needs cleared sources", and "uncleared status cannot use core/static-blocks". Verified in the current matrix, and not rejected: (a) all five `solar-system` cells have `route: core`, `rights_status: not-used`, `source_refs: [jpl-planetary-kernel]` whose own route is `not-used`, so a cell claims a core route backed by a source that is not used; (b) `stars-bright-core` name, alias, prefix and typo cells claim `demonstrated-on-sample` or `documented-not-tested` coverage with `source_refs: []`, so a coverage claim names no source; (c) a cell's `route` is never compared with its sources' routes. The page and D0 report render these cells as evidence tables, so the validator passing them is a validator that passes wrongly.
**Fix:** Require non-empty `source_refs` for any `coverage_status` other than `not-measured`, `unsupported-by-provider` and `no-source-selected`; reject `route in ("core", "static-blocks")` when `rights_status == "not-used"`; and require every referenced source's route to equal the cell route (or be explicitly listed in a `route_exceptions` field). Then correct the data rows the new rules flag.

### WR-09: Forbidden-claims scan has gaps in coverage and a very broad escape hatch

**File:** `scripts/catalogue_matrix_check.py:426-447, 460-473`
**Issue:** `SCAN_FILES` omits `docs/catalogue-owner-gates.md`, `docs/session-handoff.md` and `docs/runtime-contracts.md`, which are the documents that record gate state and the cost wording (the handoff contains the "guarantee of zero cost" sentence at line 45). `NEGATION` includes `no`, `if`, `still`, `before`, `open`, `until`, `whether`, so any sentence containing one of those words suppresses a hit ("G1 is closed, no further work", "D0 is complete if the owner replies"). `sentence_at` also splits on every `.`, so `v1.0`, `e.g.` or `0.5` cut a sentence in half and drop its negation. The docstring admits it is a "tripwire", but the check prints a plain `ok` line.
**Fix:** Add the three docs to `SCAN_FILES`; narrow `NEGATION` to explicit negators (`not`, `never`, `cannot`, `no longer`, `remains open`, `stays open`); split sentences on `. ` followed by whitespace or end rather than any `.`. Keep the seeded samples and add seeded violations that contain the weak words (`no`, `if`, `before`).

### WR-10: Reference migrator is a non-atomic read-modify-write and leaves duplicate references

**File:** `lib/features/catalog/data/legacy/legacy_reference_migrator.dart:33-54`; `lib/features/catalog/domain/identity/saved_object_reference.dart:46-54`
**Issue:** `migrateStore` reads the whole list, migrates in memory, then `writeAll` replaces the stored list. Any reference saved between the read and the write is lost, and `IReferenceStore` offers no compare-and-set, lock or transaction. Separately, two stored references to the same object (the slug `vega` and the canonical ID of Vega, which the test fixture builds on purpose) both come out as the same `ObjectId` and are written back as two rows (test asserts rows 2 and 3 both equal `vegaId.value`), so the saved list contains duplicates after migration. No store exists yet ("no object reference is persisted anywhere today"), so this is latent, but the interface is the seam Phase 15 will implement and the data-loss behaviour is baked into its contract.
**Fix:** Either specify on `IReferenceStore` that `writeAll` must be called inside the store's own serialised section and add `Future<void> replaceIfUnchanged(List<...> expected, List<...> next)`, or have the migrator take the store's lock through a `Future<T> transaction<T>(Future<T> Function(...))` method. Decide and document the duplicate policy (merge keeping the earliest `savedAt` and union of metadata, or keep both and let the UI dedupe) and test it.

### WR-11: `--core-out` can delete or overwrite any tracked file outside four directories

**File:** `scripts/catalogue_core_probe.py:84, 254-260, 394-400`
**Issue:** `refuse_shipped_path` is a denylist of `assets`, `lib`, `test`, `website`. `write_core` then runs `path.unlink(missing_ok=True)` and writes a SQLite file there. `--core-out docs/data/catalogue-id-ledger.jsonl` (or `scripts/...`, `docs/...`, `.planning/...`, `android/...`) passes the guard, unlinks the file, and replaces it with a database. The ledger is documented as irreplaceable state, and `--record` is likewise written anywhere. The guard's comment says "never written into a shipped or tracked source tree" but only four trees are covered. This needs an explicit operator flag, so it is a footgun rather than an attack, but the consequence is loss of uncommitted ledger or doc edits.
**Fix:** Invert the guard: refuse any destination inside the repository root unless it is under an ignored scratch directory, and refuse to unlink a path that already exists unless it starts with the SQLite magic bytes:
```python
if REPO in resolved.parents or resolved == REPO: raise ProbeError("core must live outside the repository", 2)
if path.exists() and path.read_bytes()[:16] != b"SQLite format 3\x00": raise ProbeError("refusing to replace a non-SQLite file", 2)
```

## Info

### IN-01: Source-record licence check uses a substring of a normalised token

**File:** `scripts/catalogue_identity_check.py:189-191, 224`
**Issue:** `licence_token(record) in licence_token(matrix)` is a substring test on strings stripped of punctuation. A `licence_ref` of `-` or any punctuation-only value (non-blank, so it passes `source_record_is_valid`) tokenises to `""`, which is "in" every matrix licence. `GPL` would pass against `LGPL`, `CC0` against `CC0-1.0`. Compare tokens exactly or against a split list of the matrix licence's tokens, and require the token to be non-empty.

### IN-02: Adapter answers "not found" for an ID the ledger minted

**File:** `lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart:51-56`
**Issue:** For an ID that `LegacyIdTable` knows but that has no seed slug (Polaris, the only SQLite-only star), `_resolve` answers `CatalogNotFound` with an incomplete scope. That is semantically allowed ("not found in what was searched") but a person following a saved Polaris reference sees "not found" for an object the app itself minted. Consider answering `CatalogUnavailable(FailureReason.providerUnavailable, message: 'bundled seed does not carry this object')` or a partial resolution from the ledger entry's name and family.

### IN-03: Probe harness duplicates the recents cap and leaves a partial file on failure

**File:** `integration_test/catalogue_capacity_probe_test.dart:40, 130-148`
**Issue:** `_recentsCapAssumed = 40` repeats `CatalogueLimits.recentsCap`, which the file's own comment calls the shared limit; import it so the value cannot drift (the validator would reject a drifted result only after a phone run). A non-200 response calls `fail` before the `IOSink` is created, but a mid-stream error leaves `astr-core-probe.db` and an unclosed sink in the app documents directory; delete the file in the `finally` block. `HttpClient` has no `connectionTimeout`, so a stalled server blocks until the 15 minute test timeout.

### IN-04: Latent crashes in prototype tooling

**File:** `scripts/catalogue_core_probe.py:269, 382`; `scripts/catalogue_capacity_check.py:317`
**Issue:** `sexagesimal` raises a bare `ValueError` on a malformed coordinate (traceback instead of a `ProbeError` naming the row); `desktop_timing` calls `rng.randint(2, min(len(key), 6))`, which raises when an alias key is one character; `run_budget` divides by `reads_per_install` which is zero when `lookups_per_day` is 0; `read_bright_stars` has no lower bound for `vmag` (`-inf` passes). All scripts call `read_text()` and `write_text()` without `encoding=`, so a non-UTF-8 locale (Windows) can corrupt or reject the non-ASCII matrix text; pass `encoding="utf-8"`.

### IN-05: Dead `SEED_FAMILY` entry and brittle inventory regex

**File:** `scripts/catalogue_id_ledger.py:56-67, 83`
**Issue:** `SEED_FAMILY` lists 33 slugs but the seed file yields 32 (the extra slug is silently ignored). The inventory is read with a regex over Dart source (`id:\s*'([^']+)',\s*name:\s*'([^']+)'`), so a seed whose name contains an escaped apostrophe or whose fields are reordered is silently missing from the inventory, and `check_inventory` then reports no problem for it. Assert that the count of regex matches equals the count of `CelestialObject(` occurrences, and fail on `SEED_FAMILY` entries that match no seed.

---

_Reviewed: 2026-12-07_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
