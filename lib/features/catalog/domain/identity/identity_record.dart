import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'catalog_object.dart';
import 'catalogue_limits.dart';
import 'identity_redirects.dart';
import 'namespaced_alias.dart';
import 'object_id.dart';

/// One alias a person typed or opened, as kept in an [IdentityRecord].
///
/// Deliberately smaller than [NamespacedAlias]: no normalised key, no language,
/// no normaliser version. The text is what the person saw.
final class IdentityAlias extends Equatable {
  const IdentityAlias({required this.namespaceWire, required this.text});

  /// The stable namespace text, such as `ngc` or `sbdb`.
  final String namespaceWire;

  /// The alias as shown, at most [CatalogueLimits.identityRecordAliasMaxBytes] bytes.
  final String text;

  @override
  List<Object?> get props => <Object?>[namespaceWire, text];
}

/// The minimal per-device note that outlives Recents eviction (D-15).
///
/// It is a note of what the person opened on this device. It is not a published
/// dataset: it is never written into a pack or sent in telemetry, and it never
/// stores raw search text, a location, a time or any physical or orbital data.
/// Exactly five keys are serialised: `v`, `id`, `family`, `name` and `aliases`.
///
/// Eviction (D-16) deletes owned payloads only. This record has no payload
/// fields, so eviction cannot touch it. The container that holds records
/// (1,000 records, least recently written evicted first, never a record a saved
/// reference points at) belongs to Phase 15; those numbers are a flagged
/// proposal (assumption A4, [CatalogueLimits.identityRecordContainerCap]).
///
/// A record for a live-only object (device scope ID) must carry at least one
/// provider alias (sbdb, gaia_dr3, norad or satcat) so the app can say details
/// need a connection and fetch them again. Callers put that alias first, because
/// only the first [CatalogueLimits.identityRecordMaxAliases] aliases are kept.
///
/// Create one through [tryCreate] or [fromJson]; both return null instead of
/// throwing, and neither relies on `assert`.
final class IdentityRecord extends Equatable {
  const IdentityRecord._({required this.id, required this.family, required this.name, required this.aliases});

  /// The record format version; the only one that exists.
  static const int schemaVersion = 1;

  /// Namespaces the app can fetch from again, so a live-only object stays reachable.
  static final Set<String> _providerNamespaces = <String>{
    AliasNamespace.sbdb.wire,
    AliasNamespace.gaiaDr3.wire,
    AliasNamespace.norad.wire,
    AliasNamespace.satcat.wire,
  };

  static const Set<String> _recordKeys = <String>{'v', 'id', 'family', 'name', 'aliases'};
  static const Set<String> _aliasKeys = <String>{'ns', 'text'};

  /// Builds a record, or returns null when it cannot be valid.
  ///
  /// Null for an empty name or one over [CatalogueLimits.identityRecordNameMaxBytes]
  /// UTF-8 bytes (bytes, not characters), for a device scope [id] without a
  /// provider alias, and for a record whose serialised form is over
  /// [CatalogueLimits.identityRecordMaxBytes]. An alias that is empty or over
  /// [CatalogueLimits.identityRecordAliasMaxBytes] bytes, or that repeats an
  /// earlier one, is dropped, and only the first
  /// [CatalogueLimits.identityRecordMaxAliases] survivors are kept.
  static IdentityRecord? tryCreate({
    required ObjectId id,
    required ObjectFamily family,
    required String name,
    List<IdentityAlias> aliases = const <IdentityAlias>[],
  }) {
    final List<IdentityAlias> kept = <IdentityAlias>[];
    for (final IdentityAlias alias in aliases) {
      if (kept.length >= CatalogueLimits.identityRecordMaxAliases) break;
      if (!_aliasFits(alias) || kept.contains(alias)) continue;
      kept.add(alias);
    }
    return _validated(id: id, family: family, name: name, aliases: kept);
  }

  /// Reads a stored record, or returns null.
  ///
  /// Stricter than [tryCreate]: it never repairs. Null for anything that is not
  /// a map with exactly the five keys, a wrong type, a bad ID, an unknown
  /// family, a version other than [schemaVersion], an alias list over the cap,
  /// an alias over its bound or repeated, and any record [tryCreate] would refuse.
  static IdentityRecord? fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) return null;
    if (json.length != _recordKeys.length || !_recordKeys.every(json.containsKey)) return null;
    final Object? version = json['v'];
    final Object? rawId = json['id'];
    final Object? rawFamily = json['family'];
    final Object? name = json['name'];
    final Object? rawAliases = json['aliases'];
    if (version != schemaVersion) return null;
    if (rawId is! String || rawFamily is! String || name is! String || rawAliases is! List<Object?>) return null;
    final ObjectId? id = ObjectId.tryParse(rawId);
    if (id == null) return null;
    ObjectFamily? family;
    for (final ObjectFamily candidate in ObjectFamily.values) {
      if (candidate.name == rawFamily) family = candidate;
    }
    if (family == null) return null;
    if (rawAliases.length > CatalogueLimits.identityRecordMaxAliases) return null;
    final List<IdentityAlias> aliases = <IdentityAlias>[];
    for (final Object? raw in rawAliases) {
      if (raw is! Map<Object?, Object?>) return null;
      if (raw.length != _aliasKeys.length || !_aliasKeys.every(raw.containsKey)) return null;
      final Object? ns = raw['ns'];
      final Object? text = raw['text'];
      if (ns is! String || text is! String) return null;
      final IdentityAlias alias = IdentityAlias(namespaceWire: ns, text: text);
      if (!_aliasFits(alias) || aliases.contains(alias)) return null;
      aliases.add(alias);
    }
    return _validated(id: id, family: family, name: name, aliases: aliases);
  }

  static bool _aliasFits(IdentityAlias alias) =>
      alias.namespaceWire.isNotEmpty &&
      alias.text.isNotEmpty &&
      utf8.encode(alias.namespaceWire).length <= CatalogueLimits.identityRecordAliasMaxBytes &&
      utf8.encode(alias.text).length <= CatalogueLimits.identityRecordAliasMaxBytes;

  /// The checks every route shares; the aliases are already bounded and unique.
  static IdentityRecord? _validated({
    required ObjectId id,
    required ObjectFamily family,
    required String name,
    required List<IdentityAlias> aliases,
  }) {
    if (name.isEmpty || utf8.encode(name).length > CatalogueLimits.identityRecordNameMaxBytes) return null;
    if (aliases.length > CatalogueLimits.identityRecordMaxAliases) return null;
    if (id.scope == ObjectIdScope.device &&
        !aliases.any((IdentityAlias a) => _providerNamespaces.contains(a.namespaceWire))) {
      return null;
    }
    final IdentityRecord record = IdentityRecord._(
      id: id,
      family: family,
      name: name,
      aliases: List<IdentityAlias>.unmodifiable(aliases),
    );
    if (record.serialisedBytes > CatalogueLimits.identityRecordMaxBytes) return null;
    return record;
  }

  /// The identity at the time of the last write; resolve it through the
  /// redirects on every read ([IdentityRecordResolver]).
  final ObjectId id;

  final ObjectFamily family;

  /// The display name, at most [CatalogueLimits.identityRecordNameMaxBytes] bytes.
  final String name;

  /// Aliases the person saw, at most [CatalogueLimits.identityRecordMaxAliases].
  final List<IdentityAlias> aliases;

  /// The UTF-8 size of [toJson] once encoded, never over
  /// [CatalogueLimits.identityRecordMaxBytes].
  int get serialisedBytes => utf8.encode(jsonEncode(toJson())).length;

  /// Exactly five keys and nothing else.
  Map<String, Object?> toJson() => <String, Object?>{
        'v': schemaVersion,
        'id': id.value,
        'family': family.name,
        'name': name,
        'aliases': <Map<String, Object?>>[
          for (final IdentityAlias alias in aliases) <String, Object?>{'ns': alias.namespaceWire, 'text': alias.text},
        ],
      };

  @override
  List<Object?> get props => <Object?>[id, family, name, aliases];
}

/// What reading a stored [IdentityRecord] through the redirects found (D-08, D-15).
sealed class IdentityRecordReadResult extends Equatable {
  const IdentityRecordReadResult();
}

/// The identity is current; the record is unchanged.
final class IdentityRecordCurrent extends IdentityRecordReadResult {
  const IdentityRecordCurrent(this.record);

  final IdentityRecord record;

  @override
  List<Object?> get props => <Object?>[record];
}

/// The identity was merged: [record] is rewritten to the survivor and [from] is
/// the old identity.
final class IdentityRecordRewritten extends IdentityRecordReadResult {
  const IdentityRecordRewritten({required this.record, required this.from});

  final IdentityRecord record;
  final ObjectId from;

  @override
  List<Object?> get props => <Object?>[record, from];
}

/// The identity was split: the record is kept and the person chooses between
/// [targets]. None is picked for them.
final class IdentityRecordSplit extends IdentityRecordReadResult {
  const IdentityRecordSplit({required this.record, required this.targets});

  final IdentityRecord record;
  final List<ObjectId> targets;

  @override
  List<Object?> get props => <Object?>[record, targets];
}

/// The source states the object is retired: the name stays, shown as no longer
/// catalogued. A stated fact, not a miss.
final class IdentityRecordRetired extends IdentityRecordReadResult {
  const IdentityRecordRetired({required this.record, required this.reason});

  final IdentityRecord record;
  final String reason;

  @override
  List<Object?> get props => <Object?>[record, reason];
}

/// The redirects could not be followed (a cycle or too long a chain) or the
/// rewritten record would be invalid. The stored record is left as it was.
final class IdentityRecordUnreadable extends IdentityRecordReadResult {
  const IdentityRecordUnreadable({required this.reason, this.fault});

  final String reason;

  /// Set when a malformed redirect chain caused this.
  final RedirectFault? fault;

  @override
  List<Object?> get props => <Object?>[reason, fault];
}

/// Reads an [IdentityRecord] through the permanent redirects (D-08, D-15).
final class IdentityRecordResolver {
  const IdentityRecordResolver(this._redirects);

  final IdentityRedirectResolver _redirects;

  /// Resolves `record.id` and answers what the record now means.
  ///
  /// A merge rewrites the record to the target. When the caller already holds
  /// the survivor's own record, pass it as [survivor] (ignored unless its ID is
  /// the merge target): its name and family win, and its aliases come first,
  /// then the merged record's, up to the alias cap.
  IdentityRecordReadResult read(IdentityRecord record, {IdentityRecord? survivor}) {
    final RedirectResolution resolution = _redirects.resolve(record.id);
    switch (resolution) {
      case RedirectFinal(id: final ObjectId finalId):
        if (finalId == record.id) return IdentityRecordCurrent(record);
        final IdentityRecord? other = survivor != null && survivor.id == finalId ? survivor : null;
        final IdentityRecord? rewritten = IdentityRecord.tryCreate(
          id: finalId,
          family: other?.family ?? record.family,
          name: other?.name ?? record.name,
          aliases: <IdentityAlias>[...?other?.aliases, ...record.aliases],
        );
        if (rewritten == null) return const IdentityRecordUnreadable(reason: 'merged record cannot be rewritten');
        return IdentityRecordRewritten(record: rewritten, from: record.id);
      case RedirectSplit(:final List<ObjectId> targets):
        return IdentityRecordSplit(record: record, targets: targets);
      case RedirectRetired(:final String reason):
        return IdentityRecordRetired(record: record, reason: reason);
      case RedirectInvalid(:final RedirectFault fault):
        return IdentityRecordUnreadable(reason: fault.name, fault: fault);
    }
  }
}
