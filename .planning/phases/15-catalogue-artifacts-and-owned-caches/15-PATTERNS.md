# Phase 15 Catalogue artifacts and owned caches — Pattern map

**Mapped:** 2026-12-18  
**Inputs:** Phase 15 context, research, D3/D4 specification and runtime contracts. Proposed destination names describe file groups and may change in planning.

## File Classification

| Destination | Role | Data flow | Closest tracked analog | Match |
| --- | --- | --- | --- | --- |
| Python catalogue builder, adapters, checkpoints and coverage | CLI, service and validator | Batch and file I/O | `scripts/catalogue_core_probe.py`, `scripts/catalogue_id_ledger.py` | Role and flow |
| Python fake-bucket publisher, rollback and rights guard | CLI and service | Batch and atomic files | `scripts/build_zone_release.py`, `scripts/catalogue_matrix_check.py` | Partial |
| Shared manifest/normaliser vectors, parser, fixtures | Config, model and tests | File I/O and validation | `docs/data/catalogue-paths-vectors.json`, `scripts/astr_catalogue_paths.py`, `scripts/astr_catalogue_paths.dart` | Role and flow |
| Dart app-support installer, reader and production provider | Service, reader and provider | File I/O and request-response | `lib/core/engine/database/database_service_mobile.dart`, `lib/features/catalog/presentation/providers/catalog_lookup_provider.dart` | Partial |
| Ledger, disposable payloads and bounded temporary search responses | Store and provider | Serialized CRUD | `lib/hive/hive.dart`, `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart` | Role and flow |
| Stable identity, redirects, independent references and limits | Model and migration | Validation and CRUD | `lib/features/catalog/domain/identity/identity_record.dart`, `identity_redirects.dart` and `catalogue_limits.dart` in the same directory, `lib/features/catalog/data/legacy/legacy_reference_migrator.dart` | Role and flow |
| Explicit detail open and guarded computation commits | Route, screen and providers | Lifecycle and request-response | `lib/app/router/app_router.dart`, `lib/features/catalog/presentation/screens/object_detail_screen.dart`, `lib/features/catalog/presentation/providers/object_detail_notifier.dart`, `lib/features/catalog/presentation/providers/rise_set_provider.dart` | Role and flow |
| Host and widget regression tests | Test | Filesystem restart, async and route lifecycle | `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart`, `test/features/catalog/presentation/screens/object_detail_screen_test.dart` | Partial |
| Catalogue and offline documentation, React and Flutter examples, source manifest | Docs, component and tooling | Runtime state, interactive examples and file sync | `website/content/catalogue-paths.mdx`, `website/content/components/status.mdx`, `website/scripts/sync-source.mjs` | Role and flow |

## Pattern Assignments

### Python build and local publication

- Source pinning and deterministic coverage have a concrete starting point in `scripts/catalogue_core_probe.py:112-124,376-389`. The probe fails before parsing if input is absent or changes, then records independent counts for objects, aliases and redirects. Use that shape for adapter verification and coverage reconciliation. The SQL digest is useful as a logical comparison; artifact manifests must also hash the actual released bytes.

  ```python
  actual = sha256_file(path)
  if actual != pin:
      raise ProbeError(f"{name} does not match its pin: expected {pin}, found {actual}", 1)
  pins[name] = {"sha256": actual, "bytes": path.stat().st_size}
  ```

- `scripts/catalogue_id_ledger.py:144-160,194-215,224-280,299-346` supplies canonical bytes, reused assignments and redirect graph checks. Preserve committed stable IDs through retries and rebuilds.
- `scripts/catalogue_matrix_check.py:61-68,86-232` validates the rights source of record. `is_cleared(status)` checks a status prefix. The publish guard also needs routing, term, pinned version and transitive inventory checks before any bucket mutation.
- `scripts/build_zone_release.py:1677-1715,1738-1764` rejects reuse of a release identity, moves materialized outputs using `os.replace` and records checksums and provenance. Adapt file-level promotion to a fake bucket with separate immutable release paths and a last-step pointer. The zone publisher does not serve as the catalogue endpoint.
- `scripts/astr_catalogue_paths.py:102-152,201-210,301-318` and `scripts/astr_catalogue_paths.dart` demonstrate block/page addressing, bounded range checks and fixture parity. Use the tracked `docs/data/catalogue-paths-vectors.json` convention for parser and normalisation vectors. Probe normalisation at `scripts/astr_catalogue_paths.py:43-54` and domain alias normalisation address different contracts. Pin the intended domain form with cross-language vectors.

### Installer and production read

- `lib/core/engine/database/database_service_mobile.dart:17-57` loads a bundled asset and opens SQLite on mobile. Preserve that independently owned engine database. Use the existing `path_provider` dependency for separate application-support storage and pin a validated release for a bounded read.
- `lib/features/catalog/presentation/providers/catalog_lookup_provider.dart:8-18` composes a typed repository from Riverpod dependencies. Its current consumer is the legacy adapter. Route artifact install/read through production provider composition and give it a bounded, tested consumer while leaving Phase 18 discovery migration in place.

  ```dart
  final ICatalogRepository repository = ref.watch(catalogRepositoryProvider);
  return LegacyCatalogLookupAdapter(repository);
  ```

- `lib/core/data/data_envelope.dart:5-34,75-92` defines availability, failure and payload invariants. Preserve provenance while serving a verified prior release as stale. Keep incomplete coverage and a confirmed absence distinct.

### Hive ledger and delayed writes

- `lib/main.dart:50,82` calls `initHive` via bootstrap and places the app under a provider container. `lib/hive/hive.dart:12-28,32-40` opens typed boxes and handles optional cache unavailability. Apply the startup/fallback pattern for the catalogue ledger and disposable boxes, with bulk artifacts kept in app-support storage.
- `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:134-157,324-367,506-537` combines one serial writer, epoch revocation and a single metadata record. Preserve the ownership check inside the awaited writer.

  ```dart
  final int epoch = _epochs[id] ?? 0;
  bool current() => _eligible(id) && epoch == (_epochs[id] ?? 0) && !_disposed;
  // At the serialized commit boundary:
  await _serial(() async {
    if (!current()) return;
    // Persist this generation's payload.
  });
  ```

  For catalogue ownership, use durable membership + a monotonic allocator in the single ledger and key payloads by ID/generation. Reconcile orphan payloads after opening, handle a failed ledger write before publishing new order, and preserve the existing weather/air ownership boundary.
- `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart:63-83,92-142,248-270` uses temp Hive directories and controlled `Completer` replies to verify persistence and request races. Extend that pattern with real close/reopen, same-ID reacquisition, serialized delayed writes and interrupted cleanup.

### Actual detail entry and identity migration

- `lib/app/router/app_router.dart:130-142` resolves `routeObjectKey` for `/catalog/:objectId` and builds `ObjectDetailScreen`. `lib/features/catalog/presentation/screens/object_detail_screen.dart:27-57` watches the notifier and calls `loadObject()` on Retry. `lib/features/catalog/presentation/providers/object_detail_notifier.dart:61-109` also calls `loadObject()` during construction and rejects superseded request generations. Record one route-open intent per visit, complete it only once identity is resolved, and preserve explicit order as lookups settle. Leave Retry and observer-driven updates outside activity counting. The separate Sky Map flow keeps its own Recents contract.
- `lib/features/catalog/presentation/providers/rise_set_provider.dart:119-152,192-194` watches observer input and uses `settledForKey` to suppress prior-context results. Check object ownership and the relevant input keys when committing retained calculations. The current Wikipedia trivia card, `lib/features/catalog/presentation/widgets/celestial_trivia_card.dart:35,66,104-105`, has a static title-keyed cache. Decide whether retained catalogue trivia becomes owned payload or remains bounded current-screen work. It cannot remain an independent persistent bypass of catalogue eviction.
- `lib/features/catalog/domain/identity/identity_redirects.dart:145-175,197-232` distinguishes final resolved IDs, splits and retirement, and checks the alias result's redirect. Use final canonical IDs as ledger keys. `lib/features/catalog/domain/identity/identity_record.dart:95-116,168-181,253-299` enforces the five-field record and offline resolution behavior. `lib/features/catalog/domain/identity/catalogue_limits.dart:4-38` owns current numerical caps and is the home of new provisional payload limits.
- `lib/features/catalog/data/legacy/legacy_reference_migrator.dart:19-29,36-61` preserves saved metadata with read/migrate/compare-and-replace. Keep saved references outside install and eviction cleanup.

  ```dart
  if (await store.replaceIfUnchanged(expected: stored, next: output)) return report;
  ```

### Catalogue/offline examples

- Update `website/content/catalogue-paths.mdx:64-76,329-349` for release, pack and ownership behavior, using verified shipped outcomes and source-backed code excerpts.
- `website/content/components/status.mdx:8-16,30-37` uses an interactive status playground and paired source excerpts for `AppStatus` in `website/src/components/app/app-feedback.tsx` and `AstrStatus` in `website/content/flutter/astr_feedback.dart`. Reuse that component and add catalogue states to the site using real inputs. If the shared component changes, mirror the Flutter file byte for byte into `lib/core/design/astr_feedback.dart` before app use. Keep the established screen copy decisions at `lib/features/catalog/presentation/screens/object_detail_screen.dart:54-90` aligned.
- Declare source files in `website/content/source/manifest.json`. `website/scripts/sync-source.mjs:14-41` reads the list and copies from the repo. Run sync and `--check`, then applicable website builds, documentation checks and visual checks. Keep website and app commits separate.

## No close analog

The repo has no full catalogue release directory/pointer transaction with candidate core confirmation, no local fake-bucket transaction that proves catalogue source rights and effective rollback, and no catalogue ledger that serializes route visits with generation-scoped writes across restart. Use Phase 15 research and the authoritative spec for those behaviors. Existing database and air-quality code provide seams and patterns only.
