// One orbit solution for one exact provider identifier: the durable identity it
// belongs to, the retained copy under its Recents owner, and the provider when
// neither answers (docs/runtime-contracts.md, "Orbit solutions").
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion, normaliseAliasKey;
import '../owned_cache/catalogue_owned_cache.dart';
import '../owned_cache/catalogue_recents_store.dart';
import '../services/satellite_observing.dart';
import '../services/small_body_observing.dart';
import 'celestrak_orbit_client.dart';
import 'orbit_provider_transport.dart';
import 'sbdb_orbit_client.dart';

/// The two provider clients. The app holds one of each.
final class OrbitProviderClients {
  const OrbitProviderClients({required this.sbdb, required this.celestrak});

  final SbdbOrbitClient sbdb;
  final CelestrakOrbitClient celestrak;
}

/// Why an identifier led to no single object.
enum OrbitIdentityProblem {
  /// Not one SBDB SPK ID or NORAD catalogue number.
  invalidAlias,

  /// The installed catalogue offers several objects; none is chosen.
  ambiguous,

  /// The installed catalogue lists the identifier for another kind of object.
  familyMismatch,

  /// The catalogue could not be read and no note holds the identifier. It may
  /// list the object, so no identity is minted.
  catalogueUnavailable,

  split,
  retired,

  /// The redirects of the noted identity cannot be followed.
  unreadable,

  /// The identity note could not be written, so no lasting identity exists.
  notKept,
}

/// The answer of one exact lookup. No variant's text holds an identifier or
/// provider data.
sealed class OrbitLookup {
  const OrbitLookup();
}

/// A solution for [objectId]. Whether it can be used at a given time is the
/// observing model's decision, not this one's.
final class OrbitSolutionFound extends OrbitLookup {
  const OrbitSolutionFound._({
    required this.objectId,
    required this.name,
    required this.alias,
    required this.orbit,
    required this.reopened,
    required _Target target,
    this.refreshFailure,
    this.retryAt,
    this.retention,
  }) : _target = target;

  final ObjectId objectId;
  final String name;
  final NamespacedAlias alias;
  final ProviderOrbit orbit;
  final _Target _target;

  /// Read from the owner's retained copy, not from the provider.
  final bool reopened;

  /// Why the provider gave nothing newer than the retained copy.
  final OrbitFetchFailure? refreshFailure;

  /// The earliest time another request would be made, when one is known.
  final DateTime? retryAt;

  /// What retaining a fetched solution did; null when the object was not a
  /// recent, or nothing was fetched.
  final RetainOutcome? retention;

  /// When the provider answered, in UTC. A reopened solution keeps it.
  DateTime get fetchedAt => orbit.fetchedAt;

  OrbitInput get input => orbit.inputFor(objectId);

  @override
  String toString() => 'OrbitSolutionFound(reopened: $reopened)';
}

/// No solution. [objectId] is set when the identity is known all the same.
final class OrbitSolutionUnavailable extends OrbitLookup {
  const OrbitSolutionUnavailable(
    this.failure, {
    required this.alias,
    this.objectId,
    this.name,
    this.retryAt,
    this.decayedOn,
  });

  final OrbitFetchFailure failure;
  final NamespacedAlias alias;
  final ObjectId? objectId;
  final String? name;
  final DateTime? retryAt;
  final DateTime? decayedOn;

  @override
  String toString() => 'OrbitSolutionUnavailable(${failure.name})';
}

final class OrbitIdentityUnresolved extends OrbitLookup {
  const OrbitIdentityUnresolved(this.problem, {this.choices = const <ObjectId>[]});

  final OrbitIdentityProblem problem;

  /// The identities a person can choose between, for an ambiguous or split one.
  final List<ObjectId> choices;

  @override
  String toString() => 'OrbitIdentityUnresolved(${problem.name})';
}

/// The caller's inputs changed while the lookup ran, so its answer is dropped.
final class OrbitLookupSuperseded extends OrbitLookup {
  const OrbitLookupSuperseded();

  @override
  String toString() => 'OrbitLookupSuperseded';
}

/// One exact provider identifier and how its solutions are read and stored.
final class _Target extends Equatable {
  const _Target._(this.alias);

  static _Target? tryParse(NamespacedAlias alias) {
    final String id = alias.text.trim();
    final bool exact = switch (alias.namespace) {
      AliasNamespace.sbdb => SbdbTarget.spkId(id) != null,
      AliasNamespace.norad => NoradCatalogNumber.tryParse(id) != null,
      _ => false,
    };
    if (!exact) return null;
    final NamespacedAlias? normal = NamespacedAlias.tryCreate(
      namespaceWire: alias.namespaceWire,
      text: id,
      key: normaliseAliasKey(alias.namespaceWire, id),
      normaliserVersion: kCatalogueNormaliserVersion,
    );
    return normal == null ? null : _Target._(normal);
  }

  /// The alias in its normal form; its text is the provider's identifier.
  final NamespacedAlias alias;

  bool get _satellite => alias.namespace == AliasNamespace.norad;
  String get id => alias.text;
  IdentityAlias get noteAlias => IdentityAlias(namespaceWire: alias.namespaceWire, text: id);
  ObjectFamily get family => _satellite ? ObjectFamily.artificialSatellite : ObjectFamily.smallBody;
  String get source => _satellite ? SatelliteObserving.source : SmallBodyObserving.source;

  /// The provider format the stored bytes are in.
  String get release => _satellite ? 'gp-csv' : SbdbOrbitParser.apiVersion;
  int get schema => _satellite ? SatelliteObserving.schemaVersion : SmallBodyObserving.schemaVersion;

  Duration get refreshAfter =>
      _satellite ? CelestrakDataset.gp.cadence : OrbitSolutionRepository.smallBodyRefresh;

  Future<OrbitFetchResult> fetch(OrbitProviderClients clients) => _satellite
      ? clients.celestrak.fetch(NoradCatalogNumber.tryParse(id)!)
      : clients.sbdb.fetch(SbdbTarget.spkId(id)!);

  OrbitFetchResult parse(Uint8List bytes, {required DateTime fetchedAt}) => _satellite
      ? CelestrakParser.gp(bytes, NoradCatalogNumber.tryParse(id)!, fetchedAt: fetchedAt)
      : SbdbOrbitParser.parse(bytes, SbdbTarget.spkId(id)!, fetchedAt: fetchedAt);

  @override
  List<Object?> get props => <Object?>[alias.namespaceWire, id];
}

typedef _Known = ({ObjectId id, String name});
typedef _Identity = ({_Known? known, OrbitIdentityUnresolved? problem});

const _Identity _unknown = (known: null, problem: null);
const OrbitIdentityUnresolved _notKept = OrbitIdentityUnresolved(OrbitIdentityProblem.notKept);

/// Resolves one exact provider identifier to an identity and a solution.
///
/// An identity comes from the installed catalogue, then from this device's
/// identity notes. A new one is minted only when the catalogue was read and the
/// provider has named the object, and only the note is written: orbit bytes are stored for the newest
/// 40 opened objects and no others. A lookup is never a visit.
final class OrbitSolutionRepository {
  OrbitSolutionRepository({
    required ICatalogLookup installed,
    required CatalogueIdentityNotes? notes,
    required IRedirectTable redirects,
    required CatalogueRecentsStore? store,
    required CatalogueOwnedCache? cache,
    required Future<OrbitProviderClients> Function() clients,
    DateTime Function()? now,
    Random? random,
  })  : _installed = installed,
        _notes = notes,
        _redirects = IdentityRecordResolver(IdentityRedirectResolver(redirects)),
        _store = store,
        _cache = cache,
        _clients = clients,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure();

  /// How long a retained asteroid or comet solution is used before JPL is
  /// asked again; Astr's choice. CelesTrak states its own interval. Neither is
  /// the element age or the model window, which the observing models apply.
  static const Duration smallBodyRefresh = Duration(days: 1);

  /// How far ahead of the clock a retained fetch time may be and still be
  /// believed.
  static const Duration _clockSlack = Duration(minutes: 5);

  static const String _kind = 'orbit';

  /// The provider's own statements that end the use of a retained solution.
  static const Set<OrbitFetchFailure> _withdrawn = <OrbitFetchFailure>{
    OrbitFetchFailure.decayed,
    OrbitFetchFailure.noCurrentElements,
    OrbitFetchFailure.noRecord,
  };

  final ICatalogLookup _installed;
  final CatalogueIdentityNotes? _notes;
  final IdentityRecordResolver _redirects;
  final CatalogueRecentsStore? _store;
  final CatalogueOwnedCache? _cache;
  final Future<OrbitProviderClients> Function() _clients;
  final DateTime Function() _now;
  final Random _random;

  /// Requests not yet answered, by identifier.
  final Map<_Target, Future<OrbitFetchResult>> _inFlight = <_Target, Future<OrbitFetchResult>>{};

  /// The identity and solution of [alias], an `sbdb` SPK ID or a `norad`
  /// catalogue number. [inputsCurrent] says whether the request that asked is
  /// still the current one; once it is not, nothing is written or answered.
  Future<OrbitLookup> resolveExact(NamespacedAlias alias, {bool Function()? inputsCurrent}) async {
    final _Target? target = _Target.tryParse(alias);
    if (target == null) return const OrbitIdentityUnresolved(OrbitIdentityProblem.invalidAlias);
    final OrbitLookup answer = await _resolve(target, inputsCurrent);
    return _isCurrent(inputsCurrent) ? answer : const OrbitLookupSuperseded();
  }

  /// Keeps [found] under [ticket], the current ownership token of its object.
  /// An older answer never replaces a newer one, unless the retained copy is
  /// stamped further ahead of the clock than [_clockSlack].
  Future<RetainOutcome> retain(OwnershipToken ticket, OrbitSolutionFound found,
      {bool Function()? inputsCurrent}) async {
    final CatalogueOwnedCache? cache = _cache;
    if (cache == null) return RetainOutcome.storageFailed;
    final _Target target = found._target;
    final ProviderOrbit orbit = found.orbit;
    final FetchedPayloadKey? key = FetchedPayloadKey.tryCreate(
      kind: _kind,
      source: target.source,
      release: target.release,
      solution: orbit.solutionId,
      schema: '${target.schema}',
    );
    if (key == null || ticket.id != found.objectId) return RetainOutcome.invalid;
    final String data = jsonEncode(<String, Object?>{
      'v': 1,
      'object': found.objectId.value,
      'ns': target.alias.namespaceWire,
      'id': target.id,
      'at': orbit.fetchedAt.toIso8601String(),
      'sha256': orbit.payloadSha256,
      'payload': base64Encode(orbit.payload),
    });
    return cache.putFetched(ticket, key, data, inputsCurrent: () {
      if (!_isCurrent(inputsCurrent)) return false;
      final ProviderOrbit? held = _reopen(ticket, target);
      if (held == null) return true;
      // A stamp from the future was left by a wrong clock and outranks nothing.
      return held.fetchedAt.isAfter(_now().toUtc().add(_clockSlack)) || !held.fetchedAt.isAfter(orbit.fetchedAt);
    });
  }

  static bool _isCurrent(bool Function()? inputsCurrent) {
    try {
      return inputsCurrent == null || inputsCurrent();
    } on Object {
      return false;
    }
  }

  Future<OrbitLookup> _resolve(_Target target, bool Function()? inputsCurrent) async {
    final _Identity identity = await _identify(target);
    if (identity.problem != null) return identity.problem!;
    _Known? known = identity.known;
    // Captured before the provider is asked (the "ticket at work start" rule).
    final OwnershipToken? ticket = known == null ? null : _cache?.ticketFor(_store?.tokenFor(known.id));
    final ProviderOrbit? held = ticket == null ? null : _reopen(ticket, target);
    if (held != null && _now().toUtc().difference(held.fetchedAt).abs() < target.refreshAfter) {
      return _found(target, known!, held, reopened: true);
    }

    // Without somewhere to keep the identity there is nothing to ask for.
    if (known == null && _notes == null) return _notKept;
    final OrbitFetchResult result = await _fetch(target);
    if (!_isCurrent(inputsCurrent)) return const OrbitLookupSuperseded();
    if (known == null) {
      final _Identity bound = await _bind(target, result, inputsCurrent);
      if (bound.problem != null) return bound.problem!;
      known = bound.known;
    }
    switch (result) {
      case OrbitFetched(:final ProviderOrbit orbit):
        // A found solution is always bound: it names the object.
        final OrbitSolutionFound found = _found(target, known!, orbit, reopened: false);
        if (ticket == null) return found;
        return _found(target, known, orbit,
            reopened: false, retention: await retain(ticket, found, inputsCurrent: inputsCurrent));
      case OrbitNotFetched(:final OrbitFetchFailure failure, :final DateTime? retryAt, :final DateTime? decayedOn):
        if (ticket != null) {
          if (_withdrawn.contains(failure)) {
            await _cache!.removeFetched(ticket,
                kind: _kind, source: target.source, inputsCurrent: () => _isCurrent(inputsCurrent));
          } else {
            // Read again: an owner evicted meanwhile has nothing to offer.
            final ProviderOrbit? retained = _reopen(ticket, target);
            if (retained != null) {
              return _found(target, known!, retained, reopened: true, refreshFailure: failure, retryAt: retryAt);
            }
          }
        }
        return OrbitSolutionUnavailable(failure,
            alias: target.alias, objectId: known?.id, name: known?.name, retryAt: retryAt, decayedOn: decayedOn);
    }
  }

  static OrbitSolutionFound _found(
    _Target target,
    _Known known,
    ProviderOrbit orbit, {
    required bool reopened,
    OrbitFetchFailure? refreshFailure,
    DateTime? retryAt,
    RetainOutcome? retention,
  }) =>
      OrbitSolutionFound._(
        objectId: known.id,
        name: known.name,
        alias: target.alias,
        orbit: orbit,
        reopened: reopened,
        target: target,
        refreshFailure: refreshFailure,
        retryAt: retryAt,
        retention: retention,
      );

  Future<_Identity> _identify(_Target target) async {
    switch (await _installed.resolveAlias(target.alias)) {
      case CatalogResolved(:final CatalogObject object):
        return object.family == target.family
            ? (known: (id: object.id, name: object.displayName), problem: null)
            : (known: null, problem: const OrbitIdentityUnresolved(OrbitIdentityProblem.familyMismatch));
      case CatalogAmbiguous(:final List<CatalogCandidate> candidates):
        return (
          known: null,
          problem: OrbitIdentityUnresolved(OrbitIdentityProblem.ambiguous,
              choices: <ObjectId>[for (final CatalogCandidate c in candidates) c.id]),
        );
      case CatalogNotFound():
        return _fromNote(target) ?? _unknown;
      // An outage is never a miss: the release may list the identifier.
      case CatalogUnavailable():
        return _fromNote(target) ??
            (known: null, problem: const OrbitIdentityUnresolved(OrbitIdentityProblem.catalogueUnavailable));
    }
  }

  /// The identity this device noted for [target], or null when it noted none.
  _Identity? _fromNote(_Target target) {
    final IdentityRecord? note = _notes?.readByAlias(target.noteAlias);
    return note == null ? null : _noted(note);
  }

  /// What a note means now, through the redirects.
  _Identity _noted(IdentityRecord note) {
    _Identity problem(OrbitIdentityProblem why, [List<ObjectId> choices = const <ObjectId>[]]) =>
        (known: null, problem: OrbitIdentityUnresolved(why, choices: choices));
    return switch (_redirects.read(note)) {
      IdentityRecordCurrent(:final IdentityRecord record) ||
      IdentityRecordRewritten(:final IdentityRecord record) =>
        (known: (id: record.id, name: record.name), problem: null),
      IdentityRecordSplit(:final List<ObjectId> targets) => problem(OrbitIdentityProblem.split, targets),
      IdentityRecordRetired() => problem(OrbitIdentityProblem.retired),
      IdentityRecordUnreadable() => problem(OrbitIdentityProblem.unreadable),
    };
  }

  /// Equal lookups share one request. It writes nothing: each caller binds the
  /// answer for itself, once it is known to be still wanted.
  Future<OrbitFetchResult> _fetch(_Target target) {
    final Future<OrbitFetchResult>? running = _inFlight[target];
    if (running != null) return running;
    final Future<OrbitFetchResult> request = _ask(target);
    _inFlight[target] = request;
    unawaited(request.whenComplete(() {
      _inFlight.remove(target);
    }));
    return request;
  }

  /// The provider's answer, refused when it names another object.
  Future<OrbitFetchResult> _ask(_Target target) async {
    final OrbitFetchResult result = await target.fetch(await _clients());
    final ProviderIdentity? named = _named(result);
    if (named != null && (named.namespace != target.alias.namespace || named.providerId != target.id)) {
      return const OrbitNotFetched(OrbitFetchFailure.identityMismatch);
    }
    return result;
  }

  static ProviderIdentity? _named(OrbitFetchResult result) => switch (result) {
        OrbitFetched(:final ProviderOrbit orbit) => orbit.identity,
        OrbitNotFetched(:final ProviderIdentity? identity) => identity,
      };

  /// The identity of [target] once [result] has named it: the note that already
  /// holds it, or a new one. A caller superseded before the note writer's turn
  /// mints nothing.
  Future<_Identity> _bind(_Target target, OrbitFetchResult result, bool Function()? inputsCurrent) async {
    final ProviderIdentity? named = _named(result);
    if (named == null) return _unknown;
    final ({IdentityRecord? record, NoteWriteOutcome outcome}) written = await _notes!.readOrBind(
      alias: target.noteAlias,
      create: () => !_isCurrent(inputsCurrent)
          ? null
          : IdentityRecord.tryCreate(
              id: ObjectId.mintDevice(_random),
              family: target.family,
              name: _noteName(named.name),
              aliases: <IdentityAlias>[target.noteAlias],
            ),
    );
    final IdentityRecord? record = written.record;
    return record == null ? (known: null, problem: _notKept) : _noted(record);
  }

  /// A provider name cut, between characters, to what a note holds.
  static String _noteName(String name) {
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

  /// The retained solution of [target] under [ticket], or null. Its key, object,
  /// identifier, fingerprint and content must all agree; it is read again by the
  /// provider parser and keeps the time it was first fetched.
  ProviderOrbit? _reopen(OwnershipToken ticket, _Target target) {
    final ({FetchedPayloadKey key, String data})? held =
        _cache?.readFetchedSlot(ticket, kind: _kind, source: target.source);
    if (held == null || held.key.release != target.release || held.key.schema != '${target.schema}') {
      return null;
    }
    try {
      final Object? json = jsonDecode(held.data);
      if (json
          case {
            'v': 1,
            'object': final String object,
            'ns': final String namespace,
            'id': final String id,
            'at': final String at,
            'sha256': final String hash,
            'payload': final String payload,
          } when object == ticket.id.value && namespace == target.alias.namespaceWire && id == target.id) {
        final Uint8List bytes = base64Decode(payload);
        if (sha256.convert(bytes).toString() != hash) return null;
        final OrbitFetchResult result = target.parse(bytes, fetchedAt: DateTime.parse(at).toUtc());
        return result is OrbitFetched && result.orbit.solutionId == held.key.solution ? result.orbit : null;
      }
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// Answers [resolveId] for the identities this device noted from a provider,
/// after the installed catalogue had no answer. A note holds identity only, so
/// every capability is stated as needing a fetched orbit.
final class IdentityNoteLookup implements ICatalogLookup {
  IdentityNoteLookup(this._inner, {required CatalogueIdentityNotes? notes, required IRedirectTable redirects})
      : _notes = notes,
        _redirects = IdentityRecordResolver(IdentityRedirectResolver(redirects));

  final ICatalogLookup _inner;
  final CatalogueIdentityNotes? _notes;
  final IdentityRecordResolver _redirects;

  static const Provenance _provenance =
      Provenance(provider: 'astr-identity-note', schemaVersion: IdentityRecord.schemaVersion);

  static final ObjectCapabilities _capabilities = ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
    for (final ObjectCapability capability in ObjectCapability.values)
      capability: const CapabilityUnsupported(
          reason: CapabilityAbsenceReason.noOrbitSolution, detail: 'An identity note holds no orbit.'),
  });

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) => _inner.resolveAlias(alias);

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final CatalogLookup found = await _inner.resolveId(id);
    if (found is CatalogResolved || found is CatalogAmbiguous) return found;
    final IdentityRecord? record = _providerNote(id);
    if (record == null) return found;
    return CatalogResolved(
      provenance: _provenance,
      object: CatalogObject(
        id: id,
        family: record.family,
        displayName: record.name,
        recordVersion: 1,
        capabilities: _capabilities,
      ),
    );
  }

  /// The provider note whose identity is now [id].
  IdentityRecord? _providerNote(ObjectId id) {
    final CatalogueIdentityNotes? notes = _notes;
    if (notes == null) return null;
    for (final ObjectId noted in <ObjectId>[id, ...notes.writeOrder.reversed]) {
      final IdentityRecord? record = switch (notes.readResolved(noted, _redirects)) {
        IdentityRecordCurrent(:final IdentityRecord record) => record,
        IdentityRecordRewritten(:final IdentityRecord record) => record,
        _ => null,
      };
      if (record != null &&
          record.id == id &&
          (record.family == ObjectFamily.smallBody || record.family == ObjectFamily.artificialSatellite)) {
        return record;
      }
    }
    return null;
  }
}
