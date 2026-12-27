import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../data/owned_cache/catalogue_detail_snapshot.dart';
import '../../data/owned_cache/catalogue_owned_cache.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/small_body_kind.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/identity/source_record.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalog_lookup_provider.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_recents_provider.dart';

/// What the detail page knows about an object the moment its identity settles:
/// its name, family, the aliases and source its record states, and a magnitude
/// when a source gave one. Nothing here depends on the observer, and nothing is
/// invented: an unknown brightness is null, never a placeholder number.
final class CatalogueDetailIdentity extends Equatable {
  const CatalogueDetailIdentity({
    required this.name,
    required this.family,
    this.subtype,
    this.aliases = const <String>[],
    this.sourceLabel,
    this.magnitude,
    this.noteOnly = false,
    this.id,
    this.providerAlias,
  });

  /// The identity of a listed [object], before its record's aliases and source
  /// are read.
  factory CatalogueDetailIdentity.fromObject(CelestialObject object) => CatalogueDetailIdentity(
        name: object.name,
        family: _familyOf(object),
        // Only the Moon is a natural satellite here (it carries an ephemeris id); any other listed satellite is a
        // man-made one.
        subtype: object.type == CelestialType.satellite && object.ephemerisId != null ? 'naturalSatellite' : null,
        magnitude: object.magnitude,
      );

  final String name;
  final ObjectFamily family;
  final String? subtype;

  /// The other names the record holds, as written (`M31`, `NGC 224`).
  final List<String> aliases;

  /// The source's name as the page words it, such as `OpenNGC` or `JPL`.
  final String? sourceLabel;

  /// The visual magnitude a source stated, or null when none did.
  final double? magnitude;

  /// Only a note this device kept, or an expired snapshot of it, backs this
  /// identity: the source is said to be the device, not a catalogue.
  final bool noteOnly;

  /// The canonical identity, when one is settled.
  final ObjectId? id;

  /// The exact provider identifier a note holds (`norad`, `sbdb`, `gaia_dr3`).
  final IdentityAlias? providerAlias;

  /// The kind the family image's pill says.
  String get kind {
    if (subtype == 'naturalSatellite') return 'Moon';
    return switch (family) {
      ObjectFamily.star => 'Star',
      ObjectFamily.deepSky => 'Deep sky',
      ObjectFamily.solarSystem => 'Solar system',
      ObjectFamily.smallBody => smallBodyKindLabel(name),
      ObjectFamily.artificialSatellite => 'Satellite',
      ObjectFamily.constellation => 'Constellation',
    };
  }

  /// The exact NORAD number a note or record holds, or null.
  String? get noradNumber {
    final IdentityAlias? held = providerAlias;
    if (held != null &&
        (held.namespaceWire == AliasNamespace.norad.wire || held.namespaceWire == AliasNamespace.satcat.wire)) {
      return held.text;
    }
    return null;
  }

  CatalogueDetailIdentity copyWith({
    List<String>? aliases,
    String? sourceLabel,
    double? magnitude,
    bool? noteOnly,
    ObjectId? id,
    IdentityAlias? providerAlias,
  }) =>
      CatalogueDetailIdentity(
        name: name,
        family: family,
        subtype: subtype,
        aliases: aliases ?? this.aliases,
        sourceLabel: sourceLabel ?? this.sourceLabel,
        magnitude: magnitude ?? this.magnitude,
        noteOnly: noteOnly ?? this.noteOnly,
        id: id ?? this.id,
        providerAlias: providerAlias ?? this.providerAlias,
      );

  @override
  List<Object?> get props =>
      <Object?>[name, family, subtype, aliases, sourceLabel, magnitude, noteOnly, id, providerAlias];

  static ObjectFamily _familyOf(CelestialObject object) => object.type == CelestialType.satellite && object.ephemerisId == null
      ? ObjectFamily.artificialSatellite
      : switch (object.type) {
          CelestialType.planet || CelestialType.satellite => ObjectFamily.solarSystem,
          CelestialType.star => ObjectFamily.star,
          CelestialType.galaxy || CelestialType.nebula || CelestialType.cluster => ObjectFamily.deepSky,
          CelestialType.constellation => ObjectFamily.constellation,
        };
}

/// The identity a resolved record states, with the aliases and source it
/// holds. A note-only record reads as saved on this device.
CatalogueDetailIdentity catalogueIdentityOf(CatalogResolved found, {bool noteOnly = false, double? magnitude}) {
  final CatalogObject object = found.object;
  final List<String> aliases = <String>[
    for (final NamespacedAlias alias in object.aliases)
      if (!alias.namespaceWire.startsWith('legacy_') && catalogueAliasLabel(alias) != object.displayName)
        catalogueAliasLabel(alias),
  ];
  IdentityAlias? provider;
  for (final NamespacedAlias alias in object.aliases) {
    if (<String>{'norad', 'sbdb', 'gaia_dr3', 'satcat'}.contains(alias.namespaceWire)) {
      provider = IdentityAlias(namespaceWire: alias.namespaceWire, text: alias.text);
      break;
    }
  }
  return CatalogueDetailIdentity(
    name: object.displayName,
    family: object.family,
    subtype: object.subtype,
    aliases: aliases.toSet().take(8).toList(),
    sourceLabel: catalogueSourceLabel(found, noteOnly: noteOnly),
    magnitude: magnitude,
    noteOnly: noteOnly,
    id: object.id,
    providerAlias: provider,
  );
}

/// An alias as the page words it: the number a catalogue states, with the
/// catalogue's name where the text is a bare number (`HIP 32349`, `NGC 224`).
String catalogueAliasLabel(NamespacedAlias alias) {
  final String text = alias.text;
  final Match? split = RegExp(r'^([A-Za-z]+)([0-9]+)$').firstMatch(text);
  return switch (alias.namespace) {
    AliasNamespace.hip => text.startsWith('HIP') ? text : 'HIP $text',
    AliasNamespace.gaiaDr3 => text.startsWith('Gaia') ? text : 'Gaia DR3 $text',
    AliasNamespace.norad => 'NORAD $text',
    AliasNamespace.satcat => 'SATCAT $text',
    AliasNamespace.pgc => text.startsWith('PGC') ? text : 'PGC $text',
    AliasNamespace.ngc || AliasNamespace.ic => split == null ? text : '${split[1]} ${split[2]}',
    _ => text,
  };
}

/// The source's name as the page words it (UI-SPEC `Source`): the catalogue the
/// record came from, never a provider internal.
String catalogueSourceLabel(CatalogResolved found, {bool noteOnly = false}) {
  if (noteOnly) return 'Saved on this device';
  final List<String> credits = <String>[
    for (final SourceRecord source in found.object.sources)
      switch (source.namespace) {
        AliasNamespace.messier || AliasNamespace.ngc || AliasNamespace.ic || AliasNamespace.pgc => 'OpenNGC',
        AliasNamespace.hip => 'Hipparcos',
        AliasNamespace.gaiaDr3 => 'Gaia DR3',
        AliasNamespace.sbdb => 'JPL',
        AliasNamespace.norad || AliasNamespace.satcat => 'CelesTrak',
        _ => source.upstreamId,
      },
  ];
  if (credits.isNotEmpty) return credits.first;
  final String provider = found.provenance.provider;
  if (provider == 'bundled-seed' || provider == 'legacy-catalog-repository') return 'Astr bundled catalogue';
  if (provider == 'astr-id-ledger') return 'Astr catalogue';
  if (provider == CatalogueSavedIdentityLookup.noteProvenance.provider) return 'Saved on this device';
  return provider;
}

/// State for the object detail screen: an object's identity facts and the
/// envelope of the lookup that produced (or failed to produce) them.
///
/// Identity facts do not depend on the observer, so a usable [object] stays
/// while the place or date changes and through a failed reload. The
/// [envelope] keeps what the lookup established: a seed miss
/// ([Availability.missingCoverage]), evidence-backed absence, unreadable data
/// and a transport failure are different outcomes, not one "not found".
///
/// An identity the catalogue does not hold as an object (a star or a satellite
/// the person chose from an online search, a published identity from a portion)
/// has an [identity] and [resolved] but no [object]: the page shows what is
/// known and says what it cannot compute.
class ObjectDetailState {
  const ObjectDetailState({
    this.object,
    this.envelope,
    this.isLoading = false,
    this.error,
    this.identity,
    this.resolved,
    this.routeProblem,
    this.snapshot,
  });

  final CelestialObject? object;

  /// The latest completed lookup, or null before the first one finishes.
  final DataEnvelope<CelestialObject>? envelope;
  final bool isLoading;

  /// A plain-words message for the latest failed or empty lookup; null after a
  /// successful one.
  final String? error;

  /// What the page shows at once; null until the identity settles. A state
  /// holding only an [object] shows the identity derived from it.
  final CatalogueDetailIdentity? identity;

  /// The record the identity settled from, for the visit it settles.
  final CatalogResolved? resolved;

  /// Why a route could not become an object, when it could not.
  final CatalogueRouteProblem? routeProblem;

  /// The compact detail to keep under the visit's owner.
  final CatalogueDetailSnapshot? snapshot;

  /// The identity the page draws: the settled one, or the one an object gives.
  CatalogueDetailIdentity? get shownIdentity {
    final CelestialObject? held = object;
    return identity ?? (held == null ? null : CatalogueDetailIdentity.fromObject(held));
  }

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
        identity: identity,
        resolved: resolved,
        routeProblem: routeProblem,
        snapshot: snapshot,
      );
}

/// Provider for object detail notifier
final StateNotifierProviderFamily<ObjectDetailNotifier, ObjectDetailState, String> objectDetailNotifierProvider =
    StateNotifierProvider.family<ObjectDetailNotifier, ObjectDetailState, String>(
  (Ref ref, String objectId) {
    final ICatalogRepository repository = ref.read(catalogRepositoryProvider);
    // A detail kept in memory belongs to the object's Recents slot: evicting
    // the object drops it, and reopening fetches again.
    invalidateWhenEvicted(ref, objectId);
    final CatalogueVisitRecorder recorder = ref.read(catalogueVisitRecorderProvider);
    final CatalogueRecentsStore? store = ref.read(catalogueRecentsStoreProvider);
    final CatalogueOwnedCache? cache = ref.read(catalogueOwnedCacheProvider);
    return ObjectDetailNotifier(repository, ref, objectId,
        ownership: () => captureOwnership(ref, objectId),
        identity: ref.read(catalogueSavedIdentityLookupProvider),
        candidate: ref.read(catalogueRouteCandidatesProvider).peek(objectId),
        canonicalFor: recorder.canonicalIdFor,
        detailSnapshot: (ObjectId id) {
          final OwnershipToken? token = store?.tokenFor(id);
          final OwnershipToken? ticket = cache?.ticketFor(token);
          if (cache == null || ticket == null) return null;
          final ({FetchedPayloadKey key, String data})? held =
              cache.readFetchedSlot(ticket, kind: CatalogueDetailSnapshot.kind, source: CatalogueDetailSnapshot.cacheSource);
          return held == null ? null : CatalogueDetailSnapshot.read(held.data, held.key, expected: id);
        });
  },
);

/// Notifier for object detail screen
class ObjectDetailNotifier extends StateNotifier<ObjectDetailState> {
  ObjectDetailNotifier(
    this._repository,
    // Kept for the call sites; the notifier reads no provider itself.
    Ref _,
    this.objectId, {
    OwnershipGuard Function() ownership = _untracked,
    CatalogueSavedIdentityLookup? identity,
    CatalogueCandidateSnapshot? candidate,
    ObjectId? Function(String routeKey)? canonicalFor,
    CatalogueDetailSnapshot? Function(ObjectId id)? detailSnapshot,
    DateTime Function() now = DateTime.now,
  })  : _ownership = ownership,
        _identity = identity,
        _candidate = candidate,
        _canonicalFor = canonicalFor ?? ObjectId.tryParse,
        _detailSnapshot = detailSnapshot,
        _now = now,
        super(const ObjectDetailState(isLoading: true)) {
    loadObject();
  }
  final ICatalogRepository _repository;
  final String objectId;

  /// Captures the object's Recents ownership when a lookup starts.
  final OwnershipGuard Function() _ownership;
  final CatalogueSavedIdentityLookup? _identity;
  final CatalogueCandidateSnapshot? _candidate;
  final ObjectId? Function(String routeKey) _canonicalFor;
  final CatalogueDetailSnapshot? Function(ObjectId id)? _detailSnapshot;
  final DateTime Function() _now;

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
    bool current() => mounted && generation == _generation && ownership.stillCurrent;

    DataEnvelope<CelestialObject> envelope;
    try {
      envelope = await _repository.getObjectData(objectId);
    } on Object {
      envelope = const DataEnvelope<CelestialObject>.failed(
        FailureReason.providerUnavailable,
        message: 'Object unavailable',
      );
    }
    if (!current()) return;

    final CelestialObject? loaded = envelope.payload;
    if (loaded == null && _isMiss(envelope)) {
      final ObjectDetailState? identityOnly = await _identityOnly(envelope, current);
      if (!current()) return;
      if (identityOnly != null) {
        state = identityOnly;
        return;
      }
    }
    // A fresh state, never copyWith: success must clear the earlier error and
    // reason. A failed reload keeps the identity facts already loaded.
    state = ObjectDetailState(
      object: loaded ?? state.object,
      envelope: envelope,
      error: loaded != null ? null : (envelope.message ?? 'Object unavailable'),
      identity: loaded == null ? state.identity : CatalogueDetailIdentity.fromObject(loaded),
      resolved: loaded == null ? state.resolved : null,
    );
    if (loaded != null) await _enrich(loaded, envelope, current);
  }

  /// The catalogue's own answer was that it does not list the object: the
  /// seed's silence and a complete source's absence. Anything else (an outage,
  /// unreadable data) is not a miss, so no note stands in for it.
  static bool _isMiss(DataEnvelope<CelestialObject> envelope) =>
      envelope.availability == Availability.missingCoverage || envelope.availability == Availability.confirmedAbsence;

  /// Settles the identity of a route the catalogue holds no object for: a
  /// canonical identity from a note or a portion, or a source identity the
  /// person chose from an online search. Null leaves the lookup's own answer.
  Future<ObjectDetailState?> _identityOnly(
      DataEnvelope<CelestialObject> envelope, bool Function() current) async {
    final CatalogueSavedIdentityLookup? lookup = _identity;
    if (lookup == null) return null;
    final CatalogueRouteResolution resolution = await lookup.resolveRoute(objectId, snapshot: _candidate);
    if (!current()) return null;
    switch (resolution) {
      case CatalogueRouteResolved(:final CatalogResolved found, :final bool noteOnly):
        final ObjectId id = found.object.id;
        final CatalogueDetailSnapshot? kept = noteOnly ? _detailSnapshot?.call(id) : null;
        final bool usable = kept != null && !kept.expired(_now());
        CatalogueDetailIdentity identity = catalogueIdentityOf(found, noteOnly: noteOnly && !usable);
        if (usable) {
          identity = identity.copyWith(
            aliases: identity.aliases,
            sourceLabel: kept.source,
            magnitude: kept.magnitude,
            noteOnly: false,
          );
        }
        final CatalogueDetailSnapshot? toKeep =
            _snapshotOf(found, identity, usable ? kept : null, noteOnly: noteOnly);
        return ObjectDetailState(
          envelope: envelope,
          identity: identity,
          resolved: found,
          snapshot: toKeep,
        );
      case CatalogueRouteLookup(:final CatalogLookup lookup):
        // An outage is never a miss; a clash is not an object either.
        return switch (lookup) {
          CatalogUnavailable(:final FailureReason reason, :final String? message) => ObjectDetailState(
              envelope: DataEnvelope<CelestialObject>.failed(reason, message: message ?? 'Object unavailable'),
              error: message ?? 'Object unavailable'),
          _ => null,
        };
      case CatalogueRouteRefused(:final CatalogueRouteProblem problem):
        // A canonical ID nothing holds keeps the lookup's own words (not
        // listed, not installed); every other refusal is typed.
        if (problem == CatalogueRouteProblem.noNote) return null;
        return ObjectDetailState(envelope: envelope, routeProblem: problem, error: 'Object unavailable');
    }
  }

  /// The compact detail to keep for a freshly chosen identity: only what the
  /// app itself composed from the validated snapshot. Never a provider payload.
  CatalogueDetailSnapshot? _snapshotOf(CatalogResolved found, CatalogueDetailIdentity identity, CatalogueDetailSnapshot? kept,
      {required bool noteOnly}) {
    if (kept != null) return kept;
    final CatalogueCandidateSnapshot? candidate = _candidate;
    if (!noteOnly || candidate == null) return null;
    final String source = candidate.sourceIds.isEmpty ? 'Catalogue index' : _sourceName(candidate.sourceIds.first);
    return CatalogueDetailSnapshot.tryCreate(
      id: found.object.id,
      family: found.object.family,
      name: found.object.displayName,
      aliases: <IdentityAlias>[
        if (identity.providerAlias case final IdentityAlias held) held,
        if (candidate.matchedAlias case final String matched when matched != found.object.displayName)
          IdentityAlias(namespaceWire: 'name', text: matched),
      ],
      source: source,
      release: candidate.sourceIds.isEmpty ? 'portion' : 'search-${candidate.sourceIds.first}',
      retrievedAt: _now(),
    );
  }

  static String _sourceName(String sourceId) => switch (sourceId) {
        'jpl_sbdb' => 'JPL',
        'celestrak_satcat' || 'active_satellites' => 'CelesTrak',
        'vizier_gaia_dr3' || 'esa_gaia_dr3' => 'Gaia DR3',
        'sesame' => 'Sesame',
        'catalogue_portions' || 'installed' => 'OpenNGC',
        _ => 'Catalogue',
      };

  /// Fills in the aliases and source a record states for an object the
  /// catalogue holds. It never blocks the object, never changes the visit, and
  /// a failure leaves the identity derived from the object.
  Future<void> _enrich(CelestialObject object, DataEnvelope<CelestialObject> envelope, bool Function() current) async {
    final CatalogueSavedIdentityLookup? lookup = _identity;
    final ObjectId? canonical = _canonicalFor(objectId);
    if (lookup == null || canonical == null) return;
    CatalogLookup found;
    try {
      found = await lookup.resolveId(canonical);
    } on Object {
      return;
    }
    if (!current() || found is! CatalogResolved || state.object?.id != object.id) return;
    state = ObjectDetailState(
      object: state.object,
      envelope: state.envelope,
      identity: catalogueIdentityOf(found, magnitude: object.magnitude),
    );
  }
}
