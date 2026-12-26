// The compact detail an object keeps under its Recents owner so that it reopens
// offline with the same identity (docs/runtime-contracts.md, "Catalogue object
// detail, as built (18-10)"). It is what the app itself composed from a settled
// identity: name, family, the aliases and brightness a source stated, and the
// source and release those came from. It is never a provider payload.
import 'dart:convert';

import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/object_id.dart';
import 'catalogue_owned_cache.dart';

/// The compact, permitted detail of one identity.
final class CatalogueDetailSnapshot {
  const CatalogueDetailSnapshot._({
    required this.id,
    required this.family,
    required this.name,
    required this.aliases,
    required this.magnitude,
    required this.source,
    required this.release,
    required this.retrievedAt,
  });

  /// The snapshot, or null when it could not be valid: an empty name, source or
  /// release, a magnitude that is not a finite number, or one over the budget
  /// (measured in UTF-8 bytes of its stored text).
  static CatalogueDetailSnapshot? tryCreate({
    required ObjectId id,
    required ObjectFamily family,
    required String name,
    required List<IdentityAlias> aliases,
    required String source,
    required String release,
    required DateTime retrievedAt,
    double? magnitude,
  }) {
    if (name.trim().isEmpty || source.trim().isEmpty || release.trim().isEmpty) return null;
    if (magnitude != null && (!magnitude.isFinite || magnitude.abs() > 40)) return null;
    final CatalogueDetailSnapshot snapshot = CatalogueDetailSnapshot._(
      id: id,
      family: family,
      name: name,
      aliases: List<IdentityAlias>.unmodifiable(aliases.take(CatalogueLimits.identityRecordMaxAliases)),
      magnitude: magnitude,
      source: source,
      release: release,
      retrievedAt: retrievedAt.toUtc(),
    );
    // The budget is in bytes: a name of multi-byte characters is short in characters but not on disk.
    return utf8.encode(snapshot.encode()).length > CatalogueLimits.ownedFetchedMaxBytes ~/ 4 ? null : snapshot;
  }

  /// The version of the stored form; the only one that exists.
  static const int schemaVersion = 1;

  /// The cache kind and source its payload is stored under.
  static const String kind = 'detail';
  static const String cacheSource = 'astr-detail';

  /// How long a snapshot is trusted for its brightness and source words. Past
  /// it the identity stays and the source reads as a note only. An unmeasured
  /// proposal, like every retained budget in this phase.
  static const Duration maxAge = Duration(days: 30);

  /// How far ahead of the clock a retrieval time may be before it counts as
  /// expired: two clocks drift a little, a wrong one keeps a time far ahead
  /// that would otherwise never age out. An unmeasured proposal.
  static const Duration clockSkew = Duration(minutes: 5);

  final ObjectId id;
  final ObjectFamily family;
  final String name;
  final List<IdentityAlias> aliases;

  /// The visual magnitude a source stated, or null when none did.
  final double? magnitude;

  /// The source's name as the screen words it, such as `Gaia DR3`.
  final String source;

  /// The source release or search the facts were taken from.
  final String release;

  final DateTime retrievedAt;

  /// Whether the facts are older than [maxAge] at [now], or were retrieved more
  /// than [clockSkew] ahead of it: a time from the future is not trusted.
  bool expired(DateTime now) {
    final Duration age = now.toUtc().difference(retrievedAt);
    return age > maxAge || -age > clockSkew;
  }

  /// The key it is stored under: one slot per object, replaced by a newer one.
  FetchedPayloadKey? get key => FetchedPayloadKey.tryCreate(
        kind: kind,
        source: cacheSource,
        release: release,
        solution: id.value,
        schema: '$schemaVersion',
      );

  String encode() => jsonEncode(<String, Object?>{
        'v': schemaVersion,
        'id': id.value,
        'family': family.name,
        'name': name,
        'aliases': <Map<String, String>>[
          for (final IdentityAlias a in aliases) <String, String>{'ns': a.namespaceWire, 'text': a.text},
        ],
        if (magnitude != null) 'mag': magnitude,
        'source': source,
        'release': release,
        'at': retrievedAt.toIso8601String(),
      });

  /// The snapshot [data] holds, read under [key], or null when it is not the
  /// one for [expected]: another object, another release or schema than the key
  /// names, an unknown family, or any field of the wrong shape.
  static CatalogueDetailSnapshot? read(String data, FetchedPayloadKey key, {required ObjectId expected}) {
    if (key.kind != kind || key.source != cacheSource || key.schema != '$schemaVersion') return null;
    if (key.solution != expected.value) return null;
    try {
      final Object? json = jsonDecode(data);
      if (json is! Map<String, Object?>) return null;
      if (json['v'] != schemaVersion || json['id'] != expected.value) return null;
      if (json['release'] != key.release) return null;
      final Object? name = json['name'];
      final Object? source = json['source'];
      final Object? at = json['at'];
      final Object? rawFamily = json['family'];
      final Object? rawAliases = json['aliases'];
      final Object? mag = json['mag'];
      if (name is! String || source is! String || at is! String || rawFamily is! String) return null;
      if (rawAliases is! List<Object?> || (mag != null && mag is! num)) return null;
      ObjectFamily? family;
      for (final ObjectFamily candidate in ObjectFamily.values) {
        if (candidate.name == rawFamily) family = candidate;
      }
      if (family == null) return null;
      final List<IdentityAlias> aliases = <IdentityAlias>[];
      for (final Object? raw in rawAliases) {
        if (raw is! Map<String, Object?>) return null;
        final Object? ns = raw['ns'];
        final Object? text = raw['text'];
        if (ns is! String || text is! String) return null;
        aliases.add(IdentityAlias(namespaceWire: ns, text: text));
      }
      return tryCreate(
        id: expected,
        family: family,
        name: name,
        aliases: aliases,
        source: source,
        release: key.release,
        retrievedAt: DateTime.parse(at),
        magnitude: (mag as num?)?.toDouble(),
      );
    } on FormatException {
      return null;
    }
  }
}
