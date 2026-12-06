// NamespacedAlias and AliasNamespace: namespace, original text, normalised key and
// normaliser version, with unknown-namespace tolerance (D-04, D-08).
// The vectors in docs/data/catalogue-identity-vectors.json are shared with
// scripts/catalogue_identity_check.py; both must pass against the same file.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vectors write long inputs as `{"repeat": char, "count": n}`.
String resolveVectorInput(Object? raw) {
  if (raw is Map<String, dynamic>) return (raw['repeat'] as String) * (raw['count'] as int);
  return raw! as String;
}

Map<String, dynamic> loadIdentityVectors() {
  final File file = File('docs/data/catalogue-identity-vectors.json');
  return json.decode(file.readAsStringSync()) as Map<String, dynamic>;
}

NamespacedAlias? createAlias({
  String? namespaceWire,
  String? text,
  String? key,
  String? normaliserVersion,
  String? language,
}) =>
    NamespacedAlias.tryCreate(
      namespaceWire: namespaceWire ?? 'messier',
      text: text ?? 'M 31',
      key: key ?? 'M31',
      normaliserVersion: normaliserVersion ?? 'prototype-1',
      language: language,
    );

void main() {
  final Map<String, dynamic> vectors = loadIdentityVectors();

  group('AliasNamespace', () {
    test('has exactly 14 values', () {
      expect(AliasNamespace.values.length, 14);
    });

    test('wire strings are snake_case and gaiaDr3 is gaia_dr3', () {
      expect(AliasNamespace.gaiaDr3.wire, 'gaia_dr3');
      expect(AliasNamespace.legacySqliteStar.wire, 'legacy_sqlite_star');
      expect(AliasNamespace.legacySqliteDso.wire, 'legacy_sqlite_dso');
      expect(AliasNamespace.legacySeed.wire, 'legacy_seed');
      expect(AliasNamespace.name.wire, 'name');
      expect(AliasNamespace.unknown.wire, 'unknown');
    });

    test('every namespace round-trips through its wire string', () {
      for (final AliasNamespace namespace in AliasNamespace.values) {
        expect(AliasNamespace.fromWire(namespace.wire), namespace, reason: namespace.wire);
      }
    });

    test('an unrecognised wire string becomes unknown without throwing', () {
      expect(AliasNamespace.fromWire('future_ns'), AliasNamespace.unknown);
      expect(AliasNamespace.fromWire(''), AliasNamespace.unknown);
      expect(AliasNamespace.fromWire('Messier'), AliasNamespace.unknown);
    });
  });

  group('NamespacedAlias', () {
    test('creates a messier alias with its wire, text, key and version', () {
      final NamespacedAlias? sut = createAlias();
      expect(sut, isNotNull);
      expect(sut!.namespace, AliasNamespace.messier);
      expect(sut.namespace.wire, 'messier');
      expect(sut.namespaceWire, 'messier');
      expect(sut.text, 'M 31');
      expect(sut.key, 'M31');
      expect(sut.normaliserVersion, 'prototype-1');
      expect(sut.language, isNull);
    });

    test('keeps the language when given', () {
      expect(createAlias(namespaceWire: 'name', text: 'Andromeda Galaxy', key: 'ANDROMEDAGALAXY', language: 'en')!.language, 'en');
    });

    test('an unknown future namespace is kept as raw wire text', () {
      final NamespacedAlias? sut = createAlias(namespaceWire: 'future_ns');
      expect(sut, isNotNull);
      expect(sut!.namespace, AliasNamespace.unknown);
      expect(sut.namespaceWire, 'future_ns');
    });

    test('returns null for empty text, empty key or empty normaliser version', () {
      expect(createAlias(text: ''), isNull);
      expect(createAlias(key: ''), isNull);
      expect(createAlias(normaliserVersion: ''), isNull);
    });

    test('returns null for an empty namespace wire', () {
      expect(createAlias(namespaceWire: ''), isNull);
    });

    test('caps text and key at 128 UTF-8 bytes', () {
      expect(createAlias(text: 'a' * 128), isNotNull);
      expect(createAlias(text: 'a' * 129), isNull);
      expect(createAlias(key: 'k' * 128), isNotNull);
      expect(createAlias(key: 'k' * 129), isNull);
      // Bytes, not characters: 65 two-byte characters are 130 bytes.
      expect(createAlias(text: 'é' * 65), isNull);
      expect(createAlias(text: 'é' * 64), isNotNull);
    });

    test('same namespace and key with different text are not equal', () {
      final NamespacedAlias? a = createAlias(text: 'M 31');
      final NamespacedAlias? b = createAlias(text: 'm31');
      expect(a, isNot(b));
      expect(a, createAlias(text: 'M 31'));
      expect(a.hashCode, createAlias(text: 'M 31').hashCode);
    });

    test('the same key in different namespaces never compares equal', () {
      expect(createAlias(namespaceWire: 'messier', key: 'M31'), isNot(createAlias(namespaceWire: 'ngc', key: 'M31')));
      expect(createAlias(namespaceWire: 'future_a'), isNot(createAlias(namespaceWire: 'future_b')));
    });
  });

  group('NamespacedAlias shared vectors', () {
    final List<dynamic> cases = vectors['aliases'] as List<dynamic>;

    for (final dynamic raw in cases) {
      final Map<String, dynamic> vector = raw as Map<String, dynamic>;
      final bool valid = vector['valid'] as bool;
      final String text = resolveVectorInput(vector['text']);
      final String key = resolveVectorInput(vector['key']);
      final String label = '${valid ? 'accepts' : 'rejects'} ${vector['namespace']} ${json.encode(text.length > 20 ? '${text.substring(0, 20)}...' : text)}'
          '${valid ? '' : ' (${vector['reason']})'}';
      test(label, () {
        final NamespacedAlias? alias = NamespacedAlias.tryCreate(
          namespaceWire: vector['namespace'] as String,
          text: text,
          key: key,
          normaliserVersion: vector['normaliser_version'] as String,
          language: vector['language'] as String?,
        );
        if (valid) {
          expect(alias, isNotNull);
          expect(alias!.namespaceWire, vector['namespace']);
          expect(alias.namespace != AliasNamespace.unknown, vector['namespace_known']);
          expect(alias.text, text);
          expect(alias.key, key);
          expect(alias.language, vector['language']);
        } else {
          expect(alias, isNull);
        }
      });
    }

    test('known_gaps entries carry input, observed and note, and are not asserted', () {
      final List<dynamic> gaps = vectors['known_gaps'] as List<dynamic>;
      expect(gaps, isNotEmpty);
      for (final dynamic raw in gaps) {
        final Map<String, dynamic> gap = raw as Map<String, dynamic>;
        expect(gap['input'], isA<String>());
        expect(gap['observed'], isNotNull);
        expect(gap['note'], isA<String>());
      }
      expect(gaps.any((dynamic g) => (g as Map<String, dynamic>)['input'] == '3I/ATLAS'), isTrue);
    });
  });
}
