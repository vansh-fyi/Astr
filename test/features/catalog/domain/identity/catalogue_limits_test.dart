// CatalogueLimits: the single home of catalogue bounds, including the Recents cap (D-16).
// The "limits" suite in docs/data/catalogue-identity-vectors.json is shared with
// scripts/catalogue_identity_check.py, so a drift in either language fails a check.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> vectors =
      json.decode(File('docs/data/catalogue-identity-vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> limits = vectors['limits'] as Map<String, dynamic>;

  group('CatalogueLimits', () {
    test('Recents keep 40 distinct opened objects', () {
      expect(CatalogueLimits.recentsCap, 40);
    });

    test('every constant equals the matching value in the shared vectors', () {
      final Map<String, int> actual = <String, int>{
        'recents_cap': CatalogueLimits.recentsCap,
        'identity_record_max_bytes': CatalogueLimits.identityRecordMaxBytes,
        'identity_record_max_aliases': CatalogueLimits.identityRecordMaxAliases,
        'identity_record_alias_max_bytes': CatalogueLimits.identityRecordAliasMaxBytes,
        'identity_record_name_max_bytes': CatalogueLimits.identityRecordNameMaxBytes,
        'identity_record_container_cap': CatalogueLimits.identityRecordContainerCap,
        'redirect_max_depth': CatalogueLimits.redirectMaxDepth,
        'lookup_candidate_cap': CatalogueLimits.lookupCandidateCap,
        'alias_text_max_bytes': CatalogueLimits.aliasTextMaxBytes,
        'alias_key_max_bytes': CatalogueLimits.aliasKeyMaxBytes,
      };
      expect(limits.keys.toSet(), actual.keys.toSet(), reason: 'vectors and Dart name the same ten limits');
      for (final MapEntry<String, int> entry in actual.entries) {
        expect(entry.value, limits[entry.key], reason: entry.key);
      }
    });
  });
}
