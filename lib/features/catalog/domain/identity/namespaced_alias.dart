import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Maximum UTF-8 size of an alias text. Moves to `CatalogueLimits` in Task 3.
const int _kAliasTextMaxBytes = 128;

/// Maximum UTF-8 size of an alias key. Moves to `CatalogueLimits` in Task 3.
const int _kAliasKeyMaxBytes = 128;

/// The namespace an alias belongs to.
///
/// The namespace dimension lets the folding rule for one namespace change
/// without changing any ObjectId: a key is only ever
/// compared inside its own namespace (D-04, D-08).
///
/// Wire strings are stable snake_case text. Anything this app version does
/// not recognise decodes to [unknown] instead of throwing, so a catalogue
/// that adds a namespace later still loads.
enum AliasNamespace {
  /// A common or proper name such as "Andromeda Galaxy".
  name('name'),
  messier('messier'),
  ngc('ngc'),
  ic('ic'),
  pgc('pgc'),
  hip('hip'),
  gaiaDr3('gaia_dr3'),

  /// JPL Small-Body Database designation.
  sbdb('sbdb'),
  norad('norad'),
  satcat('satcat'),

  /// Identifier from the retired bundled seed list, kept for migration.
  legacySeed('legacy_seed'),

  /// Identifier from the retired bundled SQLite star table, kept for migration.
  legacySqliteStar('legacy_sqlite_star'),

  /// Identifier from the retired bundled SQLite deep-sky table, kept for migration.
  legacySqliteDso('legacy_sqlite_dso'),

  /// A namespace this app version does not recognise; the raw wire string is
  /// kept on [NamespacedAlias.namespaceWire].
  unknown('unknown');

  const AliasNamespace(this.wire);

  /// The stable text used in JSON and storage.
  final String wire;

  /// Decodes a wire string; anything unrecognised returns [unknown].
  static AliasNamespace fromWire(String wire) {
    for (final AliasNamespace namespace in values) {
      if (namespace.wire == wire) return namespace;
    }
    return unknown;
  }
}

/// One way of finding an object: the text a person or a source uses, plus the
/// normalised key lookups compare.
///
/// The [key] comes from the versioned normaliser named by [normaliserVersion]
/// (the prototype in `scripts/astr_catalogue_paths.*` until Phase 18). The
/// original [text] is part of identity because it is what gets displayed.
/// Equality includes [namespaceWire], so identical keys in different
/// namespaces never compare equal.
final class NamespacedAlias extends Equatable {
  const NamespacedAlias._({
    required this.namespace,
    required this.namespaceWire,
    required this.text,
    required this.key,
    required this.normaliserVersion,
    this.language,
  });

  /// Builds an alias, or returns null when it violates a bound.
  ///
  /// Null for an empty [namespaceWire], [text], [key] or [normaliserVersion],
  /// and for a [text] or [key] over 128 UTF-8 bytes (bytes, not characters).
  /// An unrecognised [namespaceWire] is accepted and kept as
  /// [AliasNamespace.unknown].
  static NamespacedAlias? tryCreate({
    required String namespaceWire,
    required String text,
    required String key,
    required String normaliserVersion,
    String? language,
  }) {
    if (namespaceWire.isEmpty || text.isEmpty || key.isEmpty || normaliserVersion.isEmpty) return null;
    if (utf8.encode(text).length > _kAliasTextMaxBytes) return null;
    if (utf8.encode(key).length > _kAliasKeyMaxBytes) return null;
    return NamespacedAlias._(
      namespace: AliasNamespace.fromWire(namespaceWire),
      namespaceWire: namespaceWire,
      text: text,
      key: key,
      normaliserVersion: normaliserVersion,
      language: language,
    );
  }

  /// The recognised namespace, or [AliasNamespace.unknown].
  final AliasNamespace namespace;

  /// The raw wire string, equal to `namespace.wire` for a known namespace.
  final String namespaceWire;

  /// The original text as a person or source wrote it, for display.
  final String text;

  /// The normalised lookup key.
  final String key;

  /// The version of the normaliser that produced [key].
  final String normaliserVersion;

  /// Language of [text] where it matters, such as a common name.
  final String? language;

  @override
  List<Object?> get props => <Object?>[namespaceWire, text, key, normaliserVersion, language];
}
