import 'dart:convert';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../data/artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion, normaliseAliasKey;
import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/legacy/legacy_catalog_lookup_adapter.dart';
import '../../data/legacy/natural_satellite_lookup.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../data/repositories/celestrak_orbit_client.dart' show NoradCatalogNumber;
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../../domain/repositories/i_natural_satellite_directory.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_artifacts_provider.dart';
import 'catalogue_recents_provider.dart';

/// The moons of other planets, listed from the bundled JPL snapshot over the
/// installed and seed lookup paths.
final Provider<NaturalSatelliteLookup> _naturalSatelliteLookupProvider = Provider<NaturalSatelliteLookup>((Ref ref) {
  final ICatalogRepository repository = ref.watch(catalogRepositoryProvider);
  return NaturalSatelliteLookup(InstalledFirstCatalogLookup(
    installed: ref.watch(installedCatalogueProvider),
    repository: repository,
    fallback: LegacyCatalogLookupAdapter(repository),
  ));
});

/// The stable [ICatalogLookup] contract.
///
/// Exact canonical names and namespaced aliases an installed release lists are
/// resolved from its index ahead of the legacy adapter; everything else is
/// answered from the bundled seed through [LegacyCatalogLookupAdapter] on top of
/// [catalogRepositoryProvider] (D-13). [NaturalSatelliteLookup] adds the moons
/// of other planets, which keep their own identity (Phase 16, D-01).
///
/// The object detail route reads it through [catalogueSavedIdentityLookupProvider],
/// which adds the identities this device noted.
final Provider<ICatalogLookup> catalogLookupProvider =
    Provider<ICatalogLookup>((Ref ref) => ref.watch(_naturalSatelliteLookupProvider));

/// Listing and exact name search over the same moons.
final Provider<INaturalSatelliteDirectory> naturalSatelliteDirectoryProvider =
    Provider<INaturalSatelliteDirectory>((Ref ref) => ref.watch(_naturalSatelliteLookupProvider));

// --- The row a person chose ---------------------------------------------------

/// What the Objects search knew about the row the person chose, carried to the
/// detail route when it is entered. It is a candidate, never an identity: the
/// route validates it and binds it (or refuses it) before anything is shown as
/// an object.
final class CatalogueCandidateSnapshot extends Equatable {
  const CatalogueCandidateSnapshot({
    required this.routeKey,
    required this.name,
    required this.family,
    this.matchedAlias,
    this.sourceIds = const <String>[],
  });

  /// The route parameter the row opens: a canonical Astr ID, or `namespace:key`.
  final String routeKey;

  final String name;
  final ObjectFamily family;

  /// The designation the typed text matched, such as `NGC 224`.
  final String? matchedAlias;

  /// The search services that named the row, such as `jpl-sbdb`. A source
  /// identity is never bound without one.
  final List<String> sourceIds;

  @override
  List<Object?> get props => <Object?>[routeKey, name, family, matchedAlias, sourceIds];
}

/// The latest candidate snapshots the Objects screen offered, by route key.
///
/// A route reads the snapshot for its own key when it loads; a key with no
/// snapshot (a restored or shared link) can open only an identity this device
/// already noted. Bounded, newest wins, and never read by search.
final class CatalogueRouteCandidates {
  final Map<String, CatalogueCandidateSnapshot> _held = <String, CatalogueCandidateSnapshot>{};

  /// How many offered snapshots are kept.
  static const int capacity = 16;

  void offer(CatalogueCandidateSnapshot snapshot) {
    _held.remove(snapshot.routeKey);
    _held[snapshot.routeKey] = snapshot;
    while (_held.length > capacity) {
      _held.remove(_held.keys.first);
    }
  }

  CatalogueCandidateSnapshot? peek(String routeKey) => _held[routeKey];
}

final Provider<CatalogueRouteCandidates> catalogueRouteCandidatesProvider =
    Provider<CatalogueRouteCandidates>((Ref ref) => CatalogueRouteCandidates());

// --- Why a route is not an object ---------------------------------------------

/// Why a route could not become one identity, in the words of the typed answer.
enum CatalogueRouteProblem {
  /// A source identity the app has no durable note for and no candidate to bind.
  notSavedHere,

  /// A canonical ID neither the catalogue nor a note holds, and no candidate.
  noNote,

  /// The candidate's namespace, family, name or source is not one the app binds.
  notBindable,

  /// The identity could not be kept on this device, so no object was opened.
  notKept,

  /// The identity was split, retired or its redirects could not be followed.
  redirectUnreadable,
}

/// The outcome of resolving the route a person entered.
sealed class CatalogueRouteResolution {
  const CatalogueRouteResolution();
}

/// One identity, with where it came from.
final class CatalogueRouteResolved extends CatalogueRouteResolution {
  const CatalogueRouteResolved(this.found, {required this.noteOnly});

  final CatalogResolved found;

  /// The identity is known only from a note this device kept: no installed or
  /// seed record backs it, so its facts beyond the note come from a snapshot.
  final bool noteOnly;
}

/// The lookup that answered, when it was not one object.
final class CatalogueRouteLookup extends CatalogueRouteResolution {
  const CatalogueRouteLookup(this.lookup);

  final CatalogLookup lookup;
}

/// A route that cannot open an object, with the typed reason.
final class CatalogueRouteRefused extends CatalogueRouteResolution {
  const CatalogueRouteRefused(this.problem);

  final CatalogueRouteProblem problem;
}

// --- The saved identity lookup ------------------------------------------------

/// The installed and seed catalogue, then the identities this device noted.
///
/// [resolveId] follows the permanent redirects through the note (the
/// `notes.readResolved` pattern of the orbit-only `IdentityNoteLookup`, which
/// keeps its own narrower scope) and answers a note's identity for every family
/// an explicit selection can bind: stars, deep sky, small bodies, satellites and
/// the rest. A note holds identity only, so every capability is stated absent.
///
/// [resolveRoute] is the one entry of the detail route. A canonical ID is
/// resolved as it is; a `namespace:key` source identity is bound once, at the
/// explicit selection, through the existing serialized
/// `CatalogueIdentityNotes.readOrBind`. A name alone never mints a device ID: only
/// a provider namespace with a valid key, a matching family and a named search
/// service does.
final class CatalogueSavedIdentityLookup implements ICatalogLookup {
  CatalogueSavedIdentityLookup(
    this._inner, {
    required CatalogueIdentityNotes? notes,
    required IRedirectTable redirects,
    Random? random,
  })  : _notes = notes,
        _records = IdentityRecordResolver(IdentityRedirectResolver(redirects)),
        _random = random ?? Random.secure();

  final ICatalogLookup _inner;
  final CatalogueIdentityNotes? _notes;
  final IdentityRecordResolver _records;
  final Random _random;

  /// Provenance of an identity that only a note holds.
  static const Provenance noteProvenance =
      Provenance(provider: 'astr-identity-note', schemaVersion: IdentityRecord.schemaVersion);

  /// The namespaces a device identity may be bound from, with the one family
  /// each names. They are the aliases an identity note needs for a device ID.
  static const Map<String, ObjectFamily> _bindable = <String, ObjectFamily>{
    'gaia_dr3': ObjectFamily.star,
    'sbdb': ObjectFamily.smallBody,
    'norad': ObjectFamily.artificialSatellite,
  };

  static final ObjectCapabilities _noteCapabilities = ObjectCapabilities(const <ObjectCapability, CapabilityStatus>{
    ObjectCapability.position:
        CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition, detail: 'An identity note holds no direction.'),
    ObjectCapability.riseSet:
        CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition, detail: 'An identity note holds no direction.'),
    ObjectCapability.orbit:
        CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution, detail: 'An identity note holds no orbit.'),
    ObjectCapability.photometry:
        CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry, detail: 'An identity note holds no brightness.'),
    ObjectCapability.observingWindow:
        CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition, detail: 'An identity note holds no direction.'),
  });

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final CatalogLookup found = await _inner.resolveAlias(alias);
    if (found is CatalogResolved || found is CatalogAmbiguous) return found;
    final IdentityRecord? held = _notes?.readByAlias(IdentityAlias(namespaceWire: alias.namespaceWire, text: alias.text));
    if (held == null) return found;
    final CatalogueRouteResolution noted = _fromRecord(held);
    return noted is CatalogueRouteResolved ? noted.found : found;
  }

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final CatalogLookup found = await _inner.resolveId(id);
    if (found is CatalogResolved || found is CatalogAmbiguous) return found;
    final CatalogueRouteResolution noted = _noteFor(id);
    if (noted is CatalogueRouteResolved) return noted.found;
    return found;
  }

  /// Opens the identity [routeKey] names, binding [snapshot] first when it is a
  /// source identity this device has not bound yet.
  Future<CatalogueRouteResolution> resolveRoute(String routeKey, {CatalogueCandidateSnapshot? snapshot}) async {
    final ObjectId? id = ObjectId.tryParse(routeKey);
    if (id != null) return _resolveCanonical(id, snapshot: snapshot);
    final NamespacedAlias? alias = _sourceAlias(routeKey);
    if (alias == null) return const CatalogueRouteRefused(CatalogueRouteProblem.notSavedHere);
    return _resolveSource(routeKey, alias, snapshot: snapshot);
  }

  Future<CatalogueRouteResolution> _resolveCanonical(ObjectId id, {CatalogueCandidateSnapshot? snapshot}) async {
    final CatalogLookup found = await _inner.resolveId(id);
    if (found is CatalogResolved) return CatalogueRouteResolved(found, noteOnly: false);
    if (found is CatalogAmbiguous || found is CatalogUnavailable) return CatalogueRouteLookup(found);
    final CatalogueRouteResolution noted = _noteFor(id);
    if (noted is! CatalogueRouteRefused || noted.problem != CatalogueRouteProblem.noNote) return noted;
    // A published identity the catalogue and the notes do not hold yet: the
    // person chose it from a portion or a service. Keep it unchanged, under a
    // note, before any object is shown. A device identity is never rebuilt from
    // a snapshot: its provider alias is what makes the note valid.
    final CatalogueCandidateSnapshot? candidate = snapshot;
    final CatalogueIdentityNotes? notes = _notes;
    if (candidate == null || candidate.routeKey != id.value || id.scope == ObjectIdScope.device) return noted;
    final IdentityRecord? record = _record(id, candidate, const <IdentityAlias>[]);
    if (record == null) return const CatalogueRouteRefused(CatalogueRouteProblem.notBindable);
    if (notes == null) return const CatalogueRouteRefused(CatalogueRouteProblem.notKept);
    final NoteWriteOutcome written = await notes.write(record);
    if (written != NoteWriteOutcome.stored) return const CatalogueRouteRefused(CatalogueRouteProblem.notKept);
    return _fromRecord(record);
  }

  Future<CatalogueRouteResolution> _resolveSource(String routeKey, NamespacedAlias alias,
      {CatalogueCandidateSnapshot? snapshot}) async {
    // An installed identity for the same alias is kept as it is: nothing is minted.
    final CatalogLookup installed = await _inner.resolveAlias(alias);
    if (installed is CatalogResolved) return CatalogueRouteResolved(installed, noteOnly: false);
    final CatalogueIdentityNotes? notes = _notes;
    final IdentityAlias noteAlias = IdentityAlias(namespaceWire: alias.namespaceWire, text: alias.text);
    final IdentityRecord? held = notes?.readByAlias(noteAlias);
    if (held != null) return _fromRecord(held);
    final CatalogueCandidateSnapshot? candidate = snapshot;
    if (candidate == null || candidate.routeKey != routeKey) {
      return const CatalogueRouteRefused(CatalogueRouteProblem.notSavedHere);
    }
    if (!_bindableCandidate(candidate, alias)) return const CatalogueRouteRefused(CatalogueRouteProblem.notBindable);
    if (notes == null) return const CatalogueRouteRefused(CatalogueRouteProblem.notKept);
    final ({IdentityRecord? record, NoteWriteOutcome outcome}) bound = await notes.readOrBind(
      alias: noteAlias,
      create: () => _record(ObjectId.mintDevice(_random), candidate, <IdentityAlias>[noteAlias]),
    );
    final IdentityRecord? record = bound.record;
    if (record == null) {
      return CatalogueRouteRefused(
          bound.outcome == NoteWriteOutcome.stored ? CatalogueRouteProblem.notBindable : CatalogueRouteProblem.notKept);
    }
    return _fromRecord(record);
  }

  /// The note for [id], through the redirects, as an identity.
  CatalogueRouteResolution _noteFor(ObjectId id) {
    final CatalogueIdentityNotes? notes = _notes;
    if (notes == null) return const CatalogueRouteRefused(CatalogueRouteProblem.noNote);
    for (final ObjectId noted in <ObjectId>[id, ...notes.writeOrder.reversed]) {
      final IdentityRecordReadResult? read = notes.readResolved(noted, _records);
      if (read == null) continue;
      final IdentityRecord? record = switch (read) {
        IdentityRecordCurrent(:final IdentityRecord record) => record,
        IdentityRecordRewritten(:final IdentityRecord record) => record,
        _ => null,
      };
      if (record != null && record.id == id) return _fromRecord(record);
      if (noted == id && record == null) return const CatalogueRouteRefused(CatalogueRouteProblem.redirectUnreadable);
    }
    return const CatalogueRouteRefused(CatalogueRouteProblem.noNote);
  }

  CatalogueRouteResolution _fromRecord(IdentityRecord record) {
    final List<NamespacedAlias> aliases = <NamespacedAlias>[
      for (final IdentityAlias a in record.aliases)
        if (NamespacedAlias.tryCreate(
          namespaceWire: a.namespaceWire,
          text: a.text,
          key: normaliseAliasKey(a.namespaceWire, a.text),
          normaliserVersion: kCatalogueNormaliserVersion,
        )
            case final NamespacedAlias alias)
          alias,
    ];
    return CatalogueRouteResolved(
      CatalogResolved(
        provenance: noteProvenance,
        object: CatalogObject(
          id: record.id,
          family: record.family,
          displayName: record.name,
          aliases: aliases,
          recordVersion: 1,
          capabilities: _noteCapabilities,
        ),
      ),
      noteOnly: true,
    );
  }

  /// `namespace:key` as a bindable source alias, or null for any other text.
  static NamespacedAlias? _sourceAlias(String routeKey) {
    final int colon = routeKey.indexOf(':');
    if (colon <= 0 || colon == routeKey.length - 1) return null;
    final String namespace = routeKey.substring(0, colon);
    final String text = routeKey.substring(colon + 1);
    if (!_bindable.containsKey(namespace) || text.trim() != text) return null;
    final bool valid = switch (namespace) {
      'gaia_dr3' => RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(text),
      'norad' => NoradCatalogNumber.tryParse(text) != null,
      _ => text.isNotEmpty && text.length <= CatalogueLimits.identityRecordAliasMaxBytes && !text.contains(RegExp(r'[\x00-\x1f]')),
    };
    if (!valid) return null;
    return NamespacedAlias.tryCreate(
      namespaceWire: namespace,
      text: text,
      key: normaliseAliasKey(namespace, text),
      normaliserVersion: kCatalogueNormaliserVersion,
    );
  }

  /// Whether the chosen row can be bound: the family is the one its namespace
  /// names, a search service named it, and its name fits a note.
  static bool _bindableCandidate(CatalogueCandidateSnapshot candidate, NamespacedAlias alias) =>
      _bindable[alias.namespaceWire] == candidate.family &&
      candidate.sourceIds.isNotEmpty &&
      candidate.name.trim().isNotEmpty;

  static IdentityRecord? _record(ObjectId id, CatalogueCandidateSnapshot candidate, List<IdentityAlias> aliases) {
    return IdentityRecord.tryCreate(
      id: id,
      family: candidate.family,
      name: _fit(candidate.name.trim()),
      aliases: aliases,
    );
  }

  /// A name cut, between characters, to what a note holds.
  static String _fit(String name) {
    final StringBuffer kept = StringBuffer();
    int bytes = 0;
    for (final int rune in name.runes) {
      final String char = String.fromCharCode(rune);
      bytes += utf8.encode(char).length;
      if (bytes > CatalogueLimits.identityRecordNameMaxBytes) break;
      kept.write(char);
    }
    return kept.toString();
  }
}

/// The installed catalogue, then the identities this device noted.
final Provider<CatalogueSavedIdentityLookup> catalogueSavedIdentityLookupProvider =
    Provider<CatalogueSavedIdentityLookup>((Ref ref) {
  return CatalogueSavedIdentityLookup(
    ref.watch(catalogLookupProvider),
    notes: ref.watch(catalogueIdentityNotesProvider),
    redirects: ref.watch(catalogueRedirectTableProvider),
  );
});
