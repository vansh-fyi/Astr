import '../../domain/identity/saved_object_reference.dart';
import 'legacy_id_table.dart';

/// Placeholder written for the failing-test commit; the real migration follows.
final class LegacyReferenceMigrator implements ILegacyReferenceMigrator {
  const LegacyReferenceMigrator(this.table);

  final LegacyIdTable table;

  @override
  ReferenceMigrationOutcome migrateOne(StoredObjectReference reference) => ReferenceUnresolvable(reference);

  @override
  Future<ReferenceMigrationReport> migrateStore(IReferenceStore store) async =>
      const ReferenceMigrationReport(migrated: 0, alreadyCanonical: 0, unresolvable: 0);
}
