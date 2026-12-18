import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_recents_provider.dart';

/// State for the object detail screen: an object's identity facts and the
/// envelope of the lookup that produced (or failed to produce) them.
///
/// Identity facts do not depend on the observer, so a usable [object] stays
/// while the place or date changes and through a failed reload. The
/// [envelope] keeps what the lookup established: a seed miss
/// ([Availability.missingCoverage]), evidence-backed absence, unreadable data
/// and a transport failure are different outcomes, not one "not found".
class ObjectDetailState {
  const ObjectDetailState({
    this.object,
    this.envelope,
    this.isLoading = false,
    this.error,
  });

  final CelestialObject? object;

  /// The latest completed lookup, or null before the first one finishes.
  final DataEnvelope<CelestialObject>? envelope;
  final bool isLoading;

  /// A plain-words message for the latest failed or empty lookup; null after a
  /// successful one.
  final String? error;

  Availability? get availability => envelope?.availability;
  FailureReason? get reason => envelope?.reason;

  /// Retry can help only when the lookup failed to answer: not for a seed miss
  /// or confirmed absence (an answer), an unsupported request or a denial.
  bool get retryable {
    final DataEnvelope<CelestialObject>? e = envelope;
    if (e == null || e.hasPayload) return false;
    return switch (e.availability) {
      Availability.missingCoverage || Availability.confirmedAbsence => false,
      Availability.corrupt => true,
      _ => e.reason != FailureReason.unsupportedRequest && e.reason != FailureReason.denied,
    };
  }

  /// Keeps every field but the ones given. It is for the loading flag only: a
  /// completed lookup always builds a new state, because this cannot clear an
  /// earlier error.
  ObjectDetailState copyWith({bool? isLoading}) => ObjectDetailState(
        object: object,
        envelope: envelope,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

/// Provider for object detail notifier
final StateNotifierProviderFamily<ObjectDetailNotifier, ObjectDetailState, String> objectDetailNotifierProvider =
    StateNotifierProvider.family<ObjectDetailNotifier, ObjectDetailState, String>(
  (StateNotifierProviderRef<ObjectDetailNotifier, ObjectDetailState> ref, String objectId) {
    final ICatalogRepository repository = ref.read(catalogRepositoryProvider);
    // A detail kept in memory belongs to the object's Recents slot: evicting
    // the object drops it, and reopening fetches again.
    invalidateWhenEvicted(ref, objectId);
    return ObjectDetailNotifier(repository, ref, objectId,
        ownership: () => captureOwnership(ref, objectId));
  },
);

/// Notifier for object detail screen
class ObjectDetailNotifier extends StateNotifier<ObjectDetailState> {
  ObjectDetailNotifier(
    this._repository,
    this._ref,
    this.objectId, {
    OwnershipGuard Function() ownership = _untracked,
  })  : _ownership = ownership,
        super(const ObjectDetailState(isLoading: true)) {
    loadObject();
  }
  final ICatalogRepository _repository;
  final Ref _ref;
  final String objectId;

  /// Captures the object's Recents ownership when a lookup starts.
  final OwnershipGuard Function() _ownership;

  static OwnershipGuard _untracked() => OwnershipGuard.untracked;

  /// Each request owns the state until a newer one starts: an earlier answer,
  /// or one that arrives after dispose, is dropped.
  int _generation = 0;

  /// Load the object by ID. Also the Retry action.
  Future<void> loadObject() async {
    if (!mounted) return;
    final int generation = ++_generation;
    // Captured before the first await: a lookup that finishes after its object
    // was evicted or reopened under a new token is dropped, never shown or kept.
    final OwnershipGuard ownership = _ownership();
    state = state.copyWith(isLoading: true);

    DataEnvelope<CelestialObject> envelope;
    try {
      envelope = await _repository.getObjectData(objectId);
    } on Object {
      envelope = const DataEnvelope<CelestialObject>.failed(
        FailureReason.providerUnavailable,
        message: 'Object unavailable',
      );
    }
    if (!mounted || generation != _generation || !ownership.stillCurrent) return;

    final CelestialObject? loaded = envelope.payload;
    // A fresh state, never copyWith: success must clear the earlier error and
    // reason. A failed reload keeps the identity facts already loaded.
    state = ObjectDetailState(
      object: loaded ?? state.object,
      envelope: envelope,
      error: loaded != null ? null : (envelope.message ?? 'Object unavailable'),
    );
  }
}
