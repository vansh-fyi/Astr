import 'package:equatable/equatable.dart';

// RED-phase skeleton: compiles so the Task 2 tests can run and fail on their
// assertions. Replaced by the real implementation in the GREEN commit.

enum AliasNamespace {
  name,
  messier,
  ngc,
  ic,
  pgc,
  hip,
  gaiaDr3,
  sbdb,
  norad,
  satcat,
  legacySeed,
  legacySqliteStar,
  legacySqliteDso,
  unknown;

  String get wire => '';

  static AliasNamespace fromWire(String wire) => AliasNamespace.unknown;
}

final class NamespacedAlias extends Equatable {
  const NamespacedAlias._({
    required this.namespace,
    required this.namespaceWire,
    required this.text,
    required this.key,
    required this.normaliserVersion,
    this.language,
  });

  static NamespacedAlias? tryCreate({
    required String namespaceWire,
    required String text,
    required String key,
    required String normaliserVersion,
    String? language,
  }) =>
      null;

  final AliasNamespace namespace;
  final String namespaceWire;
  final String text;
  final String key;
  final String normaliserVersion;
  final String? language;

  @override
  List<Object?> get props => <Object?>[namespaceWire, text, key, normaliserVersion, language];
}
