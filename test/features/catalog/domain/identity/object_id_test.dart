// ObjectId: strict canonical parsing, scope bit and string-only representation (D-08).
// The vectors in docs/data/catalogue-identity-vectors.json are shared with
// scripts/catalogue_identity_check.py; both must pass against the same file.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/catalog/domain/identity/object_id.dart';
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

void main() {
  final Map<String, dynamic> vectors = loadIdentityVectors();

  group('ObjectId shared vectors', () {
    final List<dynamic> cases = vectors['object_ids'] as List<dynamic>;

    test('the vectors file carries at least 18 cases', () {
      expect(cases.length, greaterThanOrEqualTo(18));
    });

    for (final dynamic raw in cases) {
      final Map<String, dynamic> vector = raw as Map<String, dynamic>;
      final String input = resolveVectorInput(vector['input']);
      final bool valid = vector['valid'] as bool;
      test('${valid ? 'accepts' : 'rejects'} ${json.encode(input)}', () {
        final ObjectId? parsed = ObjectId.tryParse(input);
        if (valid) {
          expect(parsed, isNotNull);
          expect(parsed!.scope.name, vector['scope']);
          expect(parsed.value, input);
        } else {
          expect(parsed, isNull);
          expect(() => ObjectId.parse(input), throwsFormatException);
        }
      });
    }
  });

  group('ObjectId', () {
    test('scope follows the first character: 0-3 hosted, 4-7 device', () {
      expect(ObjectId.tryParse('0000000000000')!.scope, ObjectIdScope.hosted);
      expect(ObjectId.tryParse('3ZZZZZZZZZZZZ')!.scope, ObjectIdScope.hosted);
      expect(ObjectId.tryParse('4000000000000')!.scope, ObjectIdScope.device);
      expect(ObjectId.tryParse('7ZZZZZZZZZZZZ')!.scope, ObjectIdScope.device);
    });

    test('rejects out-of-range, malformed and odd text', () {
      const List<String> rejected = <String>[
        '8000000000000',
        'ZZZZZZZZZZZZZ',
        '',
        '000000000000',
        '00000000000000',
        '000000000000I',
        '000000000000O',
        '000000000000U',
        '000000000000L',
        '000000000000a',
        ' 0000000000000',
        '0000000000000\n',
        'sirius',
        '０００００００００００００',
      ];
      for (final String text in rejected) {
        expect(ObjectId.tryParse(text), isNull, reason: json.encode(text));
        expect(() => ObjectId.parse(text), throwsFormatException, reason: json.encode(text));
      }
      expect(ObjectId.tryParse(null), isNull);
    });

    test('value keeps the text exactly, above 2^53', () {
      final ObjectId sut = ObjectId.parse('3ZZZZZZZZZZZZ');
      expect(sut.value, '3ZZZZZZZZZZZZ');
      expect(sut.toString(), '3ZZZZZZZZZZZZ');
    });

    test('two parses of the same text are equal and share a hashCode', () {
      final ObjectId a = ObjectId.parse('3ZZZZZZZZZZZZ');
      final ObjectId b = ObjectId.parse('3ZZZZZZZZZZZZ');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(ObjectId.parse('4000000000000')));
    });

    test('the parse error does not echo the full input', () {
      try {
        ObjectId.parse('secret-looking-route-parameter-value');
        fail('expected FormatException');
      } on FormatException catch (e) {
        expect(e.message, isNot(contains('secret-looking-route-parameter-value')));
      }
    });
  });
}
