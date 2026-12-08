# Phase 12: Catalogue source feasibility and repository contracts - Pattern Map

**Mapped:** 2026-12-06
**Files analyzed:** 22 new/modified
**Analogs found:** 21 / 22 (all analog paths verified git-tracked: the five script/vector/manifest files via `git ls-files`; lib/test files are ordinary tracked source)

File names for new files come from 12-RESEARCH.md "Recommended file layout" and Section 5.2. No `integration_test/` directory exists today.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match Quality |
|---|---|---|---|---|
| `lib/features/catalog/domain/identity/object_id.dart` | model (value type) | transform | `lib/core/data/data_envelope.dart` (`Provenance`, Equatable) | role-match |
| `.../identity/namespaced_alias.dart` | model | transform | `lib/core/data/data_envelope.dart` | role-match |
| `.../identity/catalog_lookup.dart` (sealed result, `CoverageScope`, `AmbiguityReason`) | model (sealed union) | request-response | `lib/features/astronomy/domain/entities/astronomy_outcome.dart` | exact |
| `.../identity/catalog_object.dart` | model | CRUD | `lib/features/catalog/domain/entities/celestial_object.dart` | role-match |
| `.../identity/capability.dart` (sealed `CapabilityStatus`) | model (sealed union) | transform | `astronomy_outcome.dart` | exact |
| `.../identity/source_record.dart` (D-14) | model | transform | `Provenance` in `data_envelope.dart:36-68` | exact |
| `.../identity/identity_redirects.dart` (resolver, depth cap) | utility/service | transform | `astronomy_outcome.dart` sealed + `catalog_repository_impl.dart` `getObjectById` switch | partial |
| `.../identity/identity_record.dart` (D-15, 512 B bound) | model | CRUD | `lib/features/profile/domain/entities/saved_location.dart` | partial |
| `.../identity/catalogue_limits.dart` | config | n/a | `private _k` constants convention (CLAUDE.md) | partial |
| `lib/features/catalog/domain/repositories/i_catalog_lookup.dart` | interface | request-response | `i_catalog_repository.dart` | exact |
| `lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart` | service (adapter) | request-response | `catalog_repository_impl.dart:366-415` (envelope -> variant mapping) | role-match |
| `lib/features/catalog/data/legacy/legacy_id_table.dart` | config/utility | transform | `catalog_repository_impl.dart:72-352` seed list | role-match |
| `test/features/catalog/domain/identity/*_test.dart` | test | request-response | `test/features/catalog/data/repositories/catalog_repository_impl_test.dart` | exact |
| `test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart` | test | request-response | same | exact |
| `docs/data/catalogue-identity-vectors.json` | data/test vectors | batch | `docs/data/catalogue-paths-vectors.json` | exact |
| `docs/data/catalogue-source-matrix.json` | data (matrix) | batch | `docs/data/catalogue-paths-vectors.json` / `catalogue-paths-measurements.json` | role-match |
| `scripts/catalogue_identity_check.py` (+ `.dart` if shared vectors need both) | utility/script | batch | `scripts/astr_catalogue_paths.py` / `.dart` | exact |
| `scripts/catalogue_source_matrix_check.py` | utility/script | batch | `scripts/astr_catalogue_paths.py` `--check` | role-match |
| `integration_test/catalogue_probe_test.dart` + results validator | test (device harness) | batch | none for integration_test; `test/core/engine/database/performance_test.dart` for timing shape | partial |
| `website/content/source/manifest.json` (modify) | config | file-I/O | itself | exact |
| `website/content/catalogue-paths.mdx` (modify) | docs page | n/a | itself | exact |
| `docs/catalogue-spec.md`, `runtime-contracts.md`, `next-steps.md`, `catalogue-source-questions.md` etc. (cap 20 to 40, sent/unsent) | docs | n/a | existing text | exact |

## Pattern Assignments

### `.../identity/catalog_lookup.dart` and `capability.dart` (sealed unions)

**Analog:** `lib/features/astronomy/domain/entities/astronomy_outcome.dart` (lines 1-34)

```dart
sealed class AstronomyOutcome<T> {
  const AstronomyOutcome();
}

final class AstronomyComputed<T> extends AstronomyOutcome<T> {
  const AstronomyComputed(this.value, this.provenance);

  final T value;
  final AstronomyProvenance provenance;
}

final class AstronomyFailure<T> extends AstronomyOutcome<T> {
  const AstronomyFailure(this.kind, {required this.recoverable, this.cause});
  ...
}
```

Copy: relative imports, `const` constructors, `final class` variants, no Freezed, no extension types (do not compile at SDK 3.0.5). Reuse `FailureReason` from `lib/core/data/data_envelope.dart:24-33` in `CatalogUnavailable`. Defensive collections follow `AstronomyEventCrossings` (lines 85-90): `List<...>.unmodifiable(...)` in the initializer for `candidates` and `aliases`. Use switch expressions over sealed types, as at `catalog_repository_impl.dart:410-414`.

### `.../identity/object_id.dart`, `namespaced_alias.dart`, `source_record.dart`, `catalog_object.dart` (Equatable value types)

**Analog:** `lib/core/data/data_envelope.dart` lines 1, 36-68

```dart
import 'package:equatable/equatable.dart';

class Provenance extends Equatable {
  const Provenance({required this.provider, required this.schemaVersion, this.upstreamId, this.release, ..., this.hash});
  final String provider;
  ...
  @override
  List<Object?> get props =>
      <Object?>[provider, schemaVersion, upstreamId, release, modelVersion, fetchedAt, coveredFrom, coveredUntil, hash];
}
```

Copy: Equatable `props` with explicit `<Object?>[...]`, doc comments (`///`) on every public member. `SourceRecord` adds namespace, url, retrievedAt, sha256, licenceRef, attributionRef beside `Provenance`; do not widen `Provenance` (mirrored to site). `CatalogResolved` carries a `Provenance`. `ObjectId` is a `final class` wrapping a 13-char Crockford string, never an int (spec: no float coercion of 64-bit IDs). `CatalogObject` mirrors fields of `lib/features/catalog/domain/entities/celestial_object.dart` but must not carry `ephemerisId` (collisions: `moon` and `mercury` both 1).

### `.../identity/identity_redirects.dart`, `identity_record.dart`, `catalogue_limits.dart`

No close analog (resolver with depth cap and cycle detection is new). Use the sealed pattern above for `MergedInto`/`SplitInto`/`Retired`. For `IdentityRecord` (D-15) copy the JSON/`copyWith` plus Equatable style of `lib/features/profile/domain/entities/saved_location.dart` (id, name, createdAt fields; Hive-adapter specifics not needed). Single constants file: `CatalogueLimits.recentsCap = 40`, `identityRecordMaxBytes = 512`, `redirectMaxDepth = 8`; per CLAUDE.md, private constants use `_k`, public static constants are camelCase.

### `lib/features/catalog/domain/repositories/i_catalog_lookup.dart` (interface)

**Analog:** `lib/features/catalog/domain/repositories/i_catalog_repository.dart` (lines 1-35)

```dart
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../entities/celestial_object.dart';

/// Repository interface for accessing celestial object catalog
abstract class ICatalogRepository {
  ...
  /// ... A miss in a source that does not cover the whole catalogue (the bundled seed) is
  /// [Availability.missingCoverage], never proof of absence;
  Future<DataEnvelope<CelestialObject>> getObjectData(String id);
}
```

Copy: `I` prefix, doc comments that state completeness semantics and reference `docs/runtime-contracts.md`. Spec in research uses `abstract interface class` (precedent: `CatalogObjectSource` at `catalog_repository_impl.dart:24`). Lookup methods return `Future<CatalogLookup>` (failure is a variant, D-11); only builders/stores use `Either<Failure,T>`.

### `lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart`

**Analog:** `lib/features/catalog/data/repositories/catalog_repository_impl.dart` lines 366-415 (the envelope-to-outcome mapping and corrupt/unavailable handling) plus the source seam at lines 9-38.

```dart
if (object == null) {
  return DataEnvelope<CelestialObject>(
    availability: _source.isComplete ? Availability.confirmedAbsence : Availability.missingCoverage,
    ...
return left(switch (envelope.availability) {
  Availability.missingCoverage || Availability.confirmedAbsence => CacheFailure('Object not found: $id'),
  Availability.corrupt => DatabaseFailure(...),
  _ => CacheFailure(envelope.message ?? 'Object unavailable: $id'),
});
```

Copy: wrap `ICatalogRepository.getObjectData` (do NOT rename `CatalogObjectSource` or `getObjectData`: the website page quotes them by symbol and the build fails). Use an exhaustive `switch` over `Availability` (no `_ =>` default) so a new enum value fails compilation instead of becoming a miss. Mapping per research 5.2: available -> `CatalogResolved`; missingCoverage -> `CatalogNotFound(complete:false)`; confirmedAbsence -> `CatalogNotFound(complete:true)`; unavailable -> `CatalogUnavailable(envelope.reason)`; corrupt -> `CatalogUnavailable(malformedResponse)`; partial/stale decided in plan, never NotFound. Constructor takes the repository (DI), like `CatalogRepositoryImpl({CatalogObjectSource? source})` at line 65. Wire via `catalog_repository_provider.dart` (not read here; planner must open it).

### `lib/features/catalog/data/legacy/legacy_id_table.dart`

**Analog:** the `_catalog` static list, `catalog_repository_impl.dart:72-352` (32 `const CelestialObject(` entries). Copy the static-final-list-of-const-entries style. IDs inventory: 32 seed slugs, `pluto` (from `CelestialBody`, `highlights_feed.dart:79` passes `h.body.name`), Polaris (SQLite only), namespaces `legacySeed`, `legacySqliteStar`, `legacySqliteDso` (SQLite ids 1-4 and 1-3 overlap). Genesis IDs are an owner checkpoint; fixture IDs carry a distinct `fixture` flag.

### Tests (`test/features/catalog/domain/identity/*_test.dart`, `.../data/legacy/..._test.dart`)

**Analog:** `test/features/catalog/data/repositories/catalog_repository_impl_test.dart` (lines 1-30)

```dart
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CatalogRepositoryImpl repository;
  setUp(() { repository = CatalogRepositoryImpl(); });
  group('CatalogRepositoryImpl', () {
    test('getObjectsByType returns correct planets', () async { ... });
```

Copy: `package:astr/...` imports, `group`/`test`, typed locals (`final Either<Failure, ...> result`), Arrange/Act/Assert comments. Project rules: subject named `sut`, fixtures prefixed `t`. For shared-vector tests read JSON from `docs/data/` (as Dart script does with the vectors); the `test/features/catalog/domain/` dir currently holds only `services/`, so new `identity/` dir is new. Required cases: one test per `Availability`; outage never `CatalogNotFound`; incomplete scope never `isConfirmedMiss`; redirect cycle and depth cap; split -> ambiguous; Eagle Nebula and Antennae as cleared ambiguous fixtures; PAN-STARRS as synthetic; `C/2025 R3-A`/`-B` distinct; saved-reference migration leaves metadata untouched.

### `docs/data/catalogue-identity-vectors.json`, `catalogue-source-matrix.json`

**Analog:** `docs/data/catalogue-paths-vectors.json` — top-level keys name the suites (`normalise`, `availability`, `routing`, `queries`), each an array of `{input, key|state|route}` cases:

```json
{ "normalise": [ { "input": "C/2025 R3", "key": "C/2025R3" }, ... ] }
```

Copy: 2-space-indented JSON, one case object per entry, no comments, flat suites. Identity vectors: suites such as `legacy_ids`, `redirects`, `lookup_outcomes`. Matrix: rights register and coverage matrix rows with the controlled vocabularies in research 2.4 (every cell filled; "not-measured" valid, blank not).

### `scripts/catalogue_identity_check.py` and `catalogue_source_matrix_check.py` (+ Dart twin)

**Analog:** `scripts/astr_catalogue_paths.py` / `.dart`

Module docstring (lines 1-12) states prototype status and names the shared vectors and the Dart twin. Check pattern (lines 301-310, 453-462):

```python
def check_vectors(vectors):
    for case in vectors["normalise"]:
        assert normalise(case["input"]) == case["key"], case
...
if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run offline contract and corruption checks only")
    args = parser.parse_args()
    if args.check:
        check_vectors(json.loads((Path(__file__).resolve().parent.parent / "docs/data/catalogue-paths-vectors.json").read_text()))
        print("ok   Python catalogue contracts and corruption checks")
        raise SystemExit(0)
```

Dart twin (tail of `scripts/astr_catalogue_paths.dart`): `_expect(bool, String)` helper that writes `FAIL ...` to stderr and `exit(1)`; success line `stdout.writeln('ok   dart passes the shared vectors (...)')`. Copy: offline, no network, no secrets, `ok   ...` success line, `FAIL` + non-zero exit. Matrix checker additionally rejects blank cells and out-of-vocabulary statuses, and asserts that a hosted source has `rights_status` in the cleared set. Mark as prototype/check tooling. The results validator for device runs rejects `isPhysicalDevice == false` and debug builds (same assertion style). Wire both into an npm script alongside the existing `check:catalogue` (see website/package.json; not read, planner to confirm).

### `integration_test/catalogue_probe_test.dart` (device harness)

**No in-repo integration_test analog.** `integration_test` is absent from `pubspec.yaml` dev_dependencies (only `flutter_test`), so the plan must add `integration_test: {sdk: flutter}`. Closest timing shape: `test/core/engine/database/performance_test.dart` (lines 1-25), which uses `sqfliteFfiInit(); databaseFactory = databaseFactoryFfi;` and asserts under 100 ms. This is desktop-only and must not be cited as a phone figure. For device metadata use `device_info_plus` as in `lib/core/platform/background_sync_handler.dart:3`. Record `isPhysicalDevice`, model, OS, build mode; results JSON validated by a script as above. No Cloudflare call from the harness except owner-run step O3.

### `website/content/source/manifest.json` (modify)

**Analog:** itself. Format:

```json
{ "comment": "...", "files": [ "scripts/astr_catalogue_paths.py", "scripts/astr_catalogue_paths.dart", "docs/data/catalogue-paths-vectors.json", "docs/data/catalogue-paths-measurements.json", ... ] }
```

Add each new script, JSON and any lib file the page quotes as a repo-relative string in `files`; then run `node website/scripts/sync-source.mjs` (copy, byte for byte, `copyFileSync`) and `--check` (prints `ok   N source copies match the repository`, exit 1 on missing/differing). Any edit to a listed file requires re-sync, or `check-docs` fails.

### `website/content/catalogue-paths.mdx` (modify)

**Analog:** itself. Structure: `export const meta = { title, group, description, sections: [{ id, title }, ...] }` at top; each section `<DocSection id="..." title="...">`; tables as `<DocTable head={[...]} rows={[[...]]} />`; code via `<SourceExcerpt file="..." symbols={[...]} />`; exactly one `<CodeTabs labels={["Python","Dart"]} second={<SourceExcerpt .../>}>` (adding a second or third panel fails `check-docs`). Existing section ids: summary, identity, local, blocks, live, routing, measured, limits, implementation. Any new section must be added to both `meta.sections` and the body. Keep wording "prototype"/"candidate", never "adopted"; existing text "Not built" and "32 objects" must stay accurate. Keep symbols `CatalogObjectSource` and `getObjectData` in `catalog_repository_impl.dart` or update the page in the same change. `/catalogue-paths` is already registered in `website/scripts/check-docs.mjs` (lines 18 and 772). Follow `website/AGENTS.md`. Run website gates in a scratch copy if the owner's dev server owns `website/.next`.

## Shared Patterns

### Availability never implies absence
**Source:** `lib/core/data/data_envelope.dart:5-21` and `i_catalog_repository.dart:22-31`. Apply to: adapter, `CoverageScope`, all lookup tests. Only `complete && !truncated` yields `isConfirmedMiss`.

### Typed failure and Either
**Source:** `lib/core/error/failure.dart` (`CacheFailure`, `DatabaseFailure`; used at `catalog_repository_impl.dart:362,411-413`). Apply to builders/stores; lookup uses the sealed variant instead.

### Equatable + doc comments + relative imports
**Source:** `data_envelope.dart:1,36-68`; `catalog_repository_impl.dart:1-7` (source files use relative imports `'../../../../core/...'`, tests use `package:astr/...`).

### Prototype labelling
**Source:** `scripts/astr_catalogue_paths.py` docstring ("prototype of ... not production code"); website page "None of the three paths is built into the app". Apply to every probe, script, doc and page edit; AT-HYG, COBS, Quaero stay "candidate".

### Offline verification chain
`python3 scripts/astr_catalogue_paths.py --check`, `dart run scripts/astr_catalogue_paths.dart`, `node website/scripts/sync-source.mjs --check`, `flutter analyze`, `flutter test test/features/catalog`. Nothing here touches a live endpoint.

## No Analog Found

| File | Role | Data Flow | Reason |
|---|---|---|---|
| `identity_redirects.dart` resolver (depth cap, cycle detection) | utility | transform | No redirect/graph resolver exists; use sealed pattern plus research 5.2 |
| `integration_test/` device harness | test | batch | No `integration_test/` dir or dependency; research Section 3.2 defines protocol |
| ID ledger tooling (append-only JSONL mint) | script | batch | Nothing mints IDs today; follow research 5.3 Option A, with script style from `astr_catalogue_paths.py` |

## Metadata

**Analog search scope:** `lib/features/catalog`, `lib/features/astronomy/domain/entities`, `lib/core/data`, `scripts/`, `docs/data/`, `test/features/catalog`, `test/core/engine/database`, `website/scripts`, `website/content`.
**Files read:** about 14. Not read (planner should open): `catalog_repository_provider.dart`, `celestial_object.dart`, `saved_location.dart`, `lib/core/error/failure.dart`, `website/package.json` scripts.
**Pattern extraction date:** 2026-12-06
