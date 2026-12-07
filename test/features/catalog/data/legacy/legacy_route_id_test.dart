// Tests for routeObjectKey (plan 12-12, D-09): /catalog/<canonical Astr ID> and
// /catalog/<legacy slug> reach the same seed object, and anything else passes
// through unchanged so the repository answers missing coverage.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/legacy_route_id.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final LegacyIdTable table = LegacyIdTable.genesis;
  final ObjectId siriusId = table.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
  final ObjectId polarisId = table.entries.firstWhere((LegacyIdEntry e) => e.displayName == 'Polaris').id;

  group('routeObjectKey', () {
    test('a canonical ID maps to the seed slug and a slug stays itself', () {
      expect(routeObjectKey(siriusId.value), 'sirius');
      expect(routeObjectKey('sirius'), 'sirius');
    });

    test('every seed-backed object maps its canonical ID to its slug', () {
      for (final LegacyIdEntry entry in table.entries) {
        final String? slug = table.seedSlugFor(entry.id);
        if (slug == null) continue;
        expect(routeObjectKey(entry.id.value), slug, reason: entry.displayName);
      }
    });

    test('a device-scope ID the table never minted is passed through', () {
      expect(routeObjectKey('4000000000000'), '4000000000000');
    });

    test('the canonical ID of an object with no seed slug (Polaris) is passed through', () {
      expect(table.seedSlugFor(polarisId), isNull);
      expect(routeObjectKey(polarisId.value), polarisId.value);
    });

    test('a lowercase copy of a canonical ID is not canonical and is passed through', () {
      final String lower = siriusId.value.toLowerCase();
      expect(routeObjectKey(lower), lower);
    });

    test('path-like, empty, whitespace-padded and oversize text is passed through', () {
      final String padded = ' ${siriusId.value}';
      final String oversize = 'a' * 200;
      expect(routeObjectKey('../x'), '../x');
      expect(routeObjectKey(''), '');
      expect(routeObjectKey(padded), padded);
      expect(routeObjectKey(oversize), oversize);
    });
  });

  group('through the real seed repository', () {
    Future<ObjectDetailState> load(String parameter) async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final String key = routeObjectKey(parameter);
      // Reading the provider creates the notifier, which starts loading in its constructor.
      ObjectDetailState state = container.read(objectDetailNotifierProvider(key));
      for (int i = 0; i < 200 && state.isLoading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        state = container.read(objectDetailNotifierProvider(key));
      }
      return state;
    }

    test('the canonical sirius ID and the slug load the same object', () async {
      final ObjectDetailState byId = await load(siriusId.value);
      final ObjectDetailState bySlug = await load('sirius');
      expect(byId.object?.name, 'Sirius');
      expect(bySlug.object?.name, 'Sirius');
      expect(byId.object?.id, bySlug.object?.id);
    });

    test('an unknown canonical ID ends as missing coverage with no object, never a confirmed absence', () async {
      final ObjectDetailState state = await load('4000000000000');
      expect(state.object, isNull);
      expect(state.envelope?.availability, Availability.missingCoverage);
      expect(state.envelope?.availability, isNot(Availability.confirmedAbsence));
    });
  });
}
