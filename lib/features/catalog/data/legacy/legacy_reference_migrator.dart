import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/identity/saved_object_reference.dart';
import 'legacy_id_table.dart';

/// Moves saved object references from legacy keys to canonical Astr IDs
/// through [LegacyIdTable] (CAT-02, D-09).
///
/// It reads and writes only the object-reference list through [IReferenceStore];
/// it knows nothing about saved locations, preferences or any other stored
/// value. A reference whose identifier it cannot resolve is written back as it
/// was, so nothing a user saved is lost or rewritten.
final class LegacyReferenceMigrator implements ILegacyReferenceMigrator {
  const LegacyReferenceMigrator(this.table);

  final LegacyIdTable table;

  @override
  ReferenceMigrationOutcome migrateOne(StoredObjectReference reference) {
    // Strict parse first: only exact canonical text counts as already migrated.
    final ObjectId? canonical = ObjectId.tryParse(reference.rawId);
    if (canonical != null) {
      return ReferenceAlreadyCanonical(SavedObjectReference(id: canonical, savedAt: reference.savedAt, metadata: reference.metadata));
    }
    final ObjectId? resolved = table.canonicalFor(AliasNamespace.legacySeed, reference.rawId);
    if (resolved != null) {
      return ReferenceMigrated(SavedObjectReference(id: resolved, savedAt: reference.savedAt, metadata: reference.metadata));
    }
    return ReferenceUnresolvable(reference);
  }

  /// Read-migrate-replace rounds tried before giving up with [ReferenceStoreConflict].
  static const int maxAttempts = 3;

  @override
  Future<ReferenceMigrationReport> migrateStore(IReferenceStore store) async {
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      final List<StoredObjectReference> stored = await store.readAll();
      final List<StoredObjectReference> output = <StoredObjectReference>[];
      int migrated = 0;
      int alreadyCanonical = 0;
      int unresolvable = 0;
      for (final StoredObjectReference reference in stored) {
        switch (migrateOne(reference)) {
          case ReferenceMigrated(reference: final SavedObjectReference saved):
            migrated++;
            output.add(StoredObjectReference(rawId: saved.id.value, savedAt: saved.savedAt, metadata: saved.metadata));
          case ReferenceAlreadyCanonical():
            alreadyCanonical++;
            output.add(reference);
          case ReferenceUnresolvable():
            unresolvable++;
            output.add(reference);
        }
      }
      final ReferenceMigrationReport report =
          ReferenceMigrationReport(migrated: migrated, alreadyCanonical: alreadyCanonical, unresolvable: unresolvable);
      if (migrated == 0) return report;
      if (await store.replaceIfUnchanged(expected: stored, next: output)) return report;
    }
    throw const ReferenceStoreConflict(maxAttempts);
  }
}
