import 'package:equatable/equatable.dart';

import 'object_id.dart';

/// A saved reference as it sits in storage: the identifier may still be a
/// legacy key such as a seed slug, or already a canonical Astr ID.
///
/// No object reference is persisted anywhere in the app today (the inventory
/// of the Hive prefs, settings, locations, weather and zone boxes, the
/// GetStorage observer and GPS keys, and the SQLite locations table found
/// none), so this type exists for the migration boundary and for the saved
/// objects feature that comes later. A reference never pins a payload (D-16):
/// it holds an identity, when it was saved and caller metadata only.
final class StoredObjectReference extends Equatable {
  /// [metadata] is deep-copied into unmodifiable maps and lists, so later
  /// changes to the caller's map cannot change a stored reference.
  StoredObjectReference({required this.rawId, required this.savedAt, Map<String, Object?> metadata = const <String, Object?>{}})
      : metadata = _freezeMap(metadata);

  /// The identifier exactly as stored: a legacy key or canonical ID text.
  final String rawId;

  final DateTime savedAt;

  /// Caller metadata (a note, tags and so on), carried through unchanged.
  final Map<String, Object?> metadata;

  @override
  List<Object?> get props => <Object?>[rawId, savedAt, metadata];
}

/// A saved reference whose identifier is a canonical [ObjectId].
final class SavedObjectReference extends Equatable {
  /// [metadata] is deep-copied like [StoredObjectReference.metadata].
  SavedObjectReference({required this.id, required this.savedAt, Map<String, Object?> metadata = const <String, Object?>{}})
      : metadata = _freezeMap(metadata);

  final ObjectId id;
  final DateTime savedAt;
  final Map<String, Object?> metadata;

  @override
  List<Object?> get props => <Object?>[id, savedAt, metadata];
}

/// Where saved object references live. The seam a later phase implements over
/// real storage (Phase 15); the migrator reads and writes only through it.
///
/// There is deliberately no unconditional "write the whole list": a read, an
/// in-memory change and a blind write would drop any reference saved in
/// between. The only write is [replaceIfUnchanged].
abstract interface class IReferenceStore {
  /// Every stored reference, in stored order.
  Future<List<StoredObjectReference>> readAll();

  /// Replaces the stored list with [next] only when it still equals [expected]
  /// (the list the caller read) and returns true. When the stored list changed
  /// since it was read it writes nothing and returns false.
  ///
  /// An implementation must do the comparison and the write as one atomic step
  /// (inside the store's own lock or transaction), or the guarantee is void.
  Future<bool> replaceIfUnchanged({required List<StoredObjectReference> expected, required List<StoredObjectReference> next});
}

/// The store kept changing under the migrator, so nothing was written.
///
/// Safe to retry: a migration that wrote nothing can simply run again.
final class ReferenceStoreConflict implements Exception {
  const ReferenceStoreConflict(this.attempts);

  /// How many read-migrate-replace rounds lost the race.
  final int attempts;

  @override
  String toString() => 'ReferenceStoreConflict: the reference list changed during $attempts migration attempts; nothing was written';
}

/// The result of migrating one stored reference.
sealed class ReferenceMigrationOutcome {
  const ReferenceMigrationOutcome();
}

/// A legacy key was resolved to a canonical ID; metadata and date carried over.
final class ReferenceMigrated extends ReferenceMigrationOutcome {
  const ReferenceMigrated(this.reference);

  final SavedObjectReference reference;
}

/// The stored identifier already was a canonical ID.
final class ReferenceAlreadyCanonical extends ReferenceMigrationOutcome {
  const ReferenceAlreadyCanonical(this.reference);

  final SavedObjectReference reference;
}

/// The identifier is neither canonical nor a known legacy key. The reference is
/// kept exactly as it was, never dropped and never reported as an absent object.
final class ReferenceUnresolvable extends ReferenceMigrationOutcome {
  const ReferenceUnresolvable(this.original);

  final StoredObjectReference original;
}

/// Counts from one [ILegacyReferenceMigrator.migrateStore] run.
final class ReferenceMigrationReport extends Equatable {
  const ReferenceMigrationReport({required this.migrated, required this.alreadyCanonical, required this.unresolvable});

  final int migrated;
  final int alreadyCanonical;
  final int unresolvable;

  @override
  List<Object?> get props => <Object?>[migrated, alreadyCanonical, unresolvable];
}

/// Moves saved references from legacy keys to canonical IDs (CAT-02, D-09).
abstract interface class ILegacyReferenceMigrator {
  /// Migrates one reference without touching any store.
  ReferenceMigrationOutcome migrateOne(StoredObjectReference reference);

  /// Migrates every reference in [store], in order. Writes back only when at
  /// least one reference changed, so a second run is a no-op.
  ///
  /// The write is [IReferenceStore.replaceIfUnchanged]: if the list changed
  /// after it was read, the migration re-reads and tries again, and throws
  /// [ReferenceStoreConflict] (having written nothing) when it keeps losing.
  ///
  /// Duplicate policy: two stored rows that name the same object (the slug
  /// `vega` and the canonical ID of Vega) both migrate to the same ID and stay
  /// two rows. Migration never merges, reorders or drops saved data; telling
  /// the person one saved object once is the saved-objects feature's job.
  Future<ReferenceMigrationReport> migrateStore(IReferenceStore store);
}

Map<String, Object?> _freezeMap(Map<String, Object?> source) => Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final MapEntry<String, Object?> entry in source.entries) entry.key: _freeze(entry.value),
    });

Object? _freeze(Object? value) {
  if (value is Map) {
    return Map<Object?, Object?>.unmodifiable(<Object?, Object?>{
      for (final MapEntry<Object?, Object?> entry in value.entries) entry.key: _freeze(entry.value),
    });
  }
  if (value is List) return List<Object?>.unmodifiable(value.map<Object?>(_freeze));
  return value;
}
