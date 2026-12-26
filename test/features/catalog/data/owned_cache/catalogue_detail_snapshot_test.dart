// The compact detail an object keeps for an offline reopen is bounded and
// trusted for a limited time (IN-02, plan 18-21). Its size budget is counted in
// UTF-8 bytes, not characters, and a retrieval time well ahead of the clock
// does not stay trusted forever. Both rules are fixtures: no clock, no network.
import 'dart:convert';

import 'package:astr/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

final ObjectId _id = ObjectId.parse('0A1B2C3D4E5F6');
final DateTime _now = DateTime.utc(2026, 12, 26, 12);

/// A snapshot of [name], or null when the budget refuses it.
CatalogueDetailSnapshot? _snapshot(String name, {DateTime? at}) => CatalogueDetailSnapshot.tryCreate(
      id: _id,
      family: ObjectFamily.star,
      name: name,
      aliases: const <IdentityAlias>[],
      source: 'Gaia DR3',
      release: 'search-vizier_gaia_dr3',
      retrievedAt: at ?? _now,
      magnitude: 9.1,
    );

void main() {
  const int budget = CatalogueLimits.ownedFetchedMaxBytes ~/ 4;

  group('the size budget is counted in UTF-8 bytes', () {
    test('a name of multi-byte characters that is short in characters but over the byte budget is refused', () {
      // Each euro sign is one character and three bytes in UTF-8.
      final String name = List<String>.filled(6000, '\u20ac').join();
      expect(name.length, lessThan(budget), reason: 'by characters the name is well inside the budget');
      expect(utf8.encode(name).length, greaterThan(budget), reason: 'by bytes it is over');
      expect(_snapshot(name), isNull);
    });

    test('an ASCII name that fits is kept, and the same text is refused when it no longer fits', () {
      expect(_snapshot('Sirius'), isNotNull);
      expect(_snapshot(List<String>.filled(budget, 'a').join()), isNull, reason: 'the framing around the name tips it over');
    });

    test('a stored snapshot over the byte bound reads as absent', () {
      final CatalogueDetailSnapshot good = _snapshot('Sirius')!;
      final Map<String, Object?> stored = jsonDecode(good.encode())! as Map<String, Object?>;
      stored['name'] = List<String>.filled(6000, '\u20ac').join();
      expect(CatalogueDetailSnapshot.read(jsonEncode(stored), good.key!, expected: _id), isNull);
    });

    test('a snapshot encoded and read back under its key is unchanged', () {
      final CatalogueDetailSnapshot good = _snapshot('Sirius')!;
      final CatalogueDetailSnapshot? back = CatalogueDetailSnapshot.read(good.encode(), good.key!, expected: _id);
      expect(back, isNotNull);
      expect(back!.name, 'Sirius');
      expect(back.magnitude, 9.1);
      expect(back.source, 'Gaia DR3');
      expect(back.retrievedAt, good.retrievedAt);
      expect(back.encode(), good.encode());
    });
  });

  group('a snapshot is trusted for 30 days and never from the future', () {
    test('exactly 30 days old is not expired and 30 days and one second is', () {
      final CatalogueDetailSnapshot exact = _snapshot('Sirius', at: _now.subtract(CatalogueDetailSnapshot.maxAge))!;
      expect(exact.expired(_now), isFalse);
      final CatalogueDetailSnapshot older =
          _snapshot('Sirius', at: _now.subtract(CatalogueDetailSnapshot.maxAge + const Duration(seconds: 1)))!;
      expect(older.expired(_now), isTrue);
    });

    test('a time within the clock skew ahead of now is current and one beyond it is expired', () {
      expect(CatalogueDetailSnapshot.clockSkew, const Duration(minutes: 5));
      expect(_snapshot('Sirius', at: _now.add(const Duration(minutes: 4)))!.expired(_now), isFalse,
          reason: 'a few minutes of drift between two clocks is not a reason to distrust it');
      expect(_snapshot('Sirius', at: _now.add(const Duration(minutes: 6)))!.expired(_now), isTrue);
    });

    test('a time far in the future is expired, so a wrong device clock cannot keep it trusted forever', () {
      expect(_snapshot('Sirius', at: _now.add(const Duration(days: 3650)))!.expired(_now), isTrue);
    });
  });
}
