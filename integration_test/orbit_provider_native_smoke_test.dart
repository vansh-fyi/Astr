// Native live check of the two orbit providers through the production providers
// (Phase 16, D-09). Owner-run only, on a phone or desktop, never on the web and
// only after the live call is approved (plan 16-08). It makes at most one SBDB
// request and two CelesTrak requests (elements, then the catalogue when there
// are none).
//
// With no defines it sends nothing. Keep the values in a define file outside the
// repository and pass it with --dart-define-from-file:
//   ASTR_ORBIT_SMOKE_ENABLE  the sources to call: sbdb, celestrak or both,
//                            comma separated
//   ASTR_SBDB_SPK_ID         one SPK ID (needed for sbdb)
//   ASTR_JPL_USER_AGENT      the exact contact string the owner approved for
//                            JPL; it must equal what this build sends
//                            (needed for sbdb)
//   ASTR_CELESTRAK_CATNR     one catalogue number with current elements
//                            (needed for celestrak)
//
// The owner store is new for each run. The record of CelesTrak request times and
// stops is kept in the app's support directory, so a stop outlives the run; an
// uninstall erases it, so after a stop do not run again until it was looked
// into. No identifier, payload or contact string is printed.

// The values are compile-time defines on purpose: none is compiled in.
// ignore_for_file: do_not_use_environment
import 'dart:io';

import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const String _enabled = String.fromEnvironment('ASTR_ORBIT_SMOKE_ENABLE');
const String _spkId = String.fromEnvironment('ASTR_SBDB_SPK_ID');
const String _catalogueNumber = String.fromEnvironment('ASTR_CELESTRAK_CATNR');
const String _jplUserAgent = String.fromEnvironment('ASTR_JPL_USER_AGENT');

const AstronomyObserverSite _site = AstronomyObserverSite(
  latitudeDegrees: 51.4779,
  longitudeDegrees: -0.0015,
  timeZoneId: 'Europe/London',
  verifiedHeight: VerifiedEllipsoidalHeight(metres: 46, source: 'fixed test site'),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final Set<String> opted = <String>{for (final String source in _enabled.split(',')) source.trim()};
  final bool sbdb = opted.contains('sbdb') && _spkId.isNotEmpty && _jplUserAgent.isNotEmpty;
  final bool celestrak = opted.contains('celestrak') && _catalogueNumber.isNotEmpty;

  testWidgets('each opted-in provider answers one exact lookup', skip: !sbdb && !celestrak, (_) async {
    tzdata.initializeTimeZones();
    final Directory owner = await Directory.systemTemp.createTemp('astr-orbit-smoke-');
    final Directory support = await getApplicationSupportDirectory();
    Hive.init(owner.path);
    await openCatalogueOwnedBoxes();
    await openOrbitProviderPolicyBox(path: '${support.path}/orbit_smoke_policy');
    final ProviderContainer container = ProviderContainer();
    addTearDown(() async {
      container.dispose();
      await Hive.close();
      await owner.delete(recursive: true);
    });

    if (sbdb) {
      final String version = await container.read(orbitAppVersionProvider)();
      expect(_jplUserAgent == OrbitProviderAccess.userAgentFor(version), isTrue,
          reason: 'ASTR_JPL_USER_AGENT is not what this build sends; nothing was sent');
    }
    final CatalogueDeviceObserving observing = container.read(catalogueObservingProvider);
    final CatalogueRecentsStore store = container.read(catalogueRecentsStoreProvider)!;
    final CatalogueIdentityNotes notes = container.read(catalogueIdentityNotesProvider)!;
    expect(store.recents, isEmpty);

    final Map<String, NamespacedAlias> aliases = <String, NamespacedAlias>{
      if (sbdb) 'sbdb': _alias('sbdb', _spkId),
      if (celestrak) 'norad': _alias('norad', _catalogueNumber),
    };
    final List<OrbitSolutionFound> found = <OrbitSolutionFound>[];
    for (final MapEntry<String, NamespacedAlias> alias in aliases.entries) {
      final OrbitLookup answer = await observing.resolveExactProviderOrbit(alias.value);
      // The text of an answer holds its kind and nothing else.
      debugPrint('ASTR_ORBIT_SMOKE ${alias.key}: $answer');
      expect(answer is OrbitSolutionFound, isTrue, reason: '${alias.key}: $answer');
      found.add(answer as OrbitSolutionFound);
    }

    // An ordinary lookup adds identity notes and nothing else.
    expect(store.recents, isEmpty);
    expect(notes.writeOrder.length == found.length, isTrue);
    expect(Hive.box<String>('catalogueRecentPayloads').isEmpty, isTrue);

    for (final OrbitSolutionFound solution in found) {
      await store.visit(solution.objectId, sequence: store.nextVisitSequence());
      final OwnershipToken token = store.tokenFor(solution.objectId)!;
      expect(await observing.retainOrbit(token, solution), RetainOutcome.retained);

      // Served from storage, so no second request is made.
      final OrbitLookup again = await observing.resolveExactProviderOrbit(solution.alias);
      expect(again is OrbitSolutionFound && again.reopened && again.fetchedAt == solution.fetchedAt, isTrue,
          reason: '${solution.alias.namespaceWire}: $again');

      final CatalogueObservationRequest request = CatalogueObservationRequest(
          objectId: solution.objectId, site: _site, instant: DateTime.now().toUtc(), orbit: solution.input);
      final Object answer = await observing.position(request);
      // A satellite is refused until its element age is measured.
      debugPrint('ASTR_ORBIT_SMOKE ${solution.alias.namespaceWire} position: '
          '${answer is CatalogueObservationUnsupported ? answer.cause.name : answer.runtimeType}');
    }
  });
}

NamespacedAlias _alias(String namespace, String id) =>
    NamespacedAlias.tryCreate(namespaceWire: namespace, text: id, key: id, normaliserVersion: 'alias-1')!;
