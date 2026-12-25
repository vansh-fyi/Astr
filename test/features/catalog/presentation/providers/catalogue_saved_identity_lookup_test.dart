// CatalogueSavedIdentityLookup (18-10): the installed and seed catalogue first,
// then the identities this device noted, and the one place a source identity a
// person chose becomes a device identity. A name alone never mints an ID; a
// provider identifier does only with a valid key, the family its namespace
// names and a search service that named the row; the bind goes through the
// serialized readOrBind, so two callers can never bind one alias to two IDs.
// Real Hive boxes in a temporary directory; nothing here touches a network.
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart' show Provenance;
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// An installed catalogue that lists only what a test gives it.
class _Installed implements ICatalogLookup {
  final Map<ObjectId, CatalogObject> byId = <ObjectId, CatalogObject>{};
  final Map<String, CatalogObject> byAlias = <String, CatalogObject>{};
  int asked = 0;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    asked++;
    final CatalogObject? object = byId[id];
    return object == null
        ? CatalogNotFound(_seedScope())
        : CatalogResolved(object: object, provenance: const Provenance(provider: 'installed', schemaVersion: 1));
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    asked++;
    final CatalogObject? object = byAlias['${alias.namespaceWire}:${alias.text}'];
    return object == null
        ? CatalogNotFound(_seedScope())
        : CatalogResolved(object: object, provenance: const Provenance(provider: 'installed', schemaVersion: 1));
  }
}

CoverageScope _seedScope() => CoverageScope(sourceReleases: const <String>{'seed'}, mode: QueryMode.exact, complete: false);

class _Redirects implements IRedirectTable {
  final Map<ObjectId, IdentityRedirect> links = <ObjectId, IdentityRedirect>{};
  @override
  IdentityRedirect? redirectFor(ObjectId id) => links[id];
}

CatalogObject _object(String id, String name, ObjectFamily family) => CatalogObject(
      id: ObjectId.parse(id),
      family: family,
      displayName: name,
      recordVersion: 1,
      capabilities: ObjectCapabilities(const <ObjectCapability, CapabilityStatus>{
        ObjectCapability.position: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition),
        ObjectCapability.riseSet: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition),
        ObjectCapability.orbit: CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
        ObjectCapability.photometry: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry),
        ObjectCapability.observingWindow: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition),
      }),
    );

CatalogueCandidateSnapshot _gaia({List<String> sources = const <String>['vizier_gaia_dr3'], ObjectFamily family = ObjectFamily.star}) =>
    CatalogueCandidateSnapshot(
        routeKey: 'gaia_dr3:4472832130942575872', name: 'Gaia DR3 4472832130942575872', family: family, sourceIds: sources);

const String _hosted = '0A1B2C3D4E5F6';

void main() {
  late Directory directory;
  late Box<String> box;
  late CatalogueIdentityNotes notes;
  late _Installed installed;
  late _Redirects redirects;
  late CatalogueSavedIdentityLookup lookup;

  CatalogueSavedIdentityLookup build({CatalogueIdentityNotes? withNotes, bool noNotes = false}) =>
      CatalogueSavedIdentityLookup(installed, notes: noNotes ? null : (withNotes ?? notes), redirects: redirects);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-saved-identity-');
    Hive.init(directory.path);
    box = await Hive.openBox<String>('notes');
    notes = CatalogueIdentityNotes.open(box: box);
    installed = _Installed();
    redirects = _Redirects();
    lookup = build();
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  CatalogueRouteResolved resolved(CatalogueRouteResolution r) {
    expect(r, isA<CatalogueRouteResolved>(), reason: '$r');
    return r as CatalogueRouteResolved;
  }

  CatalogueRouteProblem refused(CatalogueRouteResolution r) {
    expect(r, isA<CatalogueRouteRefused>(), reason: '$r');
    return (r as CatalogueRouteRefused).problem;
  }

  group('a source identity chosen from a search', () {
    test('is bound once to a device identity that names its provider alias, and the same row opens the same one', () async {
      final CatalogueRouteResolved first = resolved(await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia()));
      final ObjectId id = first.found.object.id;
      expect(id.scope, ObjectIdScope.device);
      expect(first.found.object.displayName, 'Gaia DR3 4472832130942575872');
      expect(first.found.object.family, ObjectFamily.star);
      expect(first.noteOnly, isTrue);
      expect(first.found.provenance, CatalogueSavedIdentityLookup.noteProvenance);
      expect(notes.read(id)!.aliases, const <IdentityAlias>[IdentityAlias(namespaceWire: 'gaia_dr3', text: '4472832130942575872')]);
      // Replay of the same alias: the held note answers, nothing new is minted.
      final CatalogueRouteResolved again = resolved(await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia()));
      expect(again.found.object.id, id);
      expect(notes.writeOrder, <ObjectId>[id]);
    });

    test('two callers racing for one alias get one identity', () async {
      final List<CatalogueRouteResolution> both = await Future.wait(<Future<CatalogueRouteResolution>>[
        lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia()),
        build().resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia()),
      ]);
      expect(resolved(both[0]).found.object.id, resolved(both[1]).found.object.id);
      expect(notes.writeOrder, hasLength(1));
    });

    test('an installed identity for the alias is kept unchanged and nothing is minted', () async {
      final CatalogObject listed = _object(_hosted, 'Gaia listed', ObjectFamily.star);
      installed.byAlias['gaia_dr3:4472832130942575872'] = listed;
      final CatalogueRouteResolved found = resolved(await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia()));
      expect(found.found.object.id, listed.id);
      expect(found.noteOnly, isFalse);
      expect(notes.writeOrder, isEmpty);
    });

    test('a name alone, an unlisted namespace and an invalid key never mint an ID', () async {
      expect(refused(await lookup.resolveRoute('name:andromeda', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(refused(await lookup.resolveRoute('ngc:224', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(refused(await lookup.resolveRoute('gaia_dr3:0123', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(refused(await lookup.resolveRoute('gaia_dr3:abc', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(refused(await lookup.resolveRoute('norad:0', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(refused(await lookup.resolveRoute('Sirius', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
      expect(notes.writeOrder, isEmpty);
    });

    test('a row no search service named, or whose family is not its namespace\'s, is not bindable', () async {
      expect(refused(await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia(sources: const <String>[]))),
          CatalogueRouteProblem.notBindable);
      expect(refused(await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia(family: ObjectFamily.smallBody))),
          CatalogueRouteProblem.notBindable);
      expect(notes.writeOrder, isEmpty);
    });

    test('with no candidate (a restored link) only an identity this device already noted opens', () async {
      expect(refused(await lookup.resolveRoute('gaia_dr3:4472832130942575872')), CatalogueRouteProblem.notSavedHere);
      await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia());
      final CatalogueRouteResolved restored = resolved(await lookup.resolveRoute('gaia_dr3:4472832130942575872'));
      expect(restored.found.object.displayName, 'Gaia DR3 4472832130942575872');
      // A candidate offered for another route key is not this route's candidate.
      expect(refused(await lookup.resolveRoute('gaia_dr3:99', snapshot: _gaia())), CatalogueRouteProblem.notSavedHere);
    });

    test('a note that cannot be kept is a typed refusal, and nothing is bound', () async {
      final CatalogueIdentityNotes full = CatalogueIdentityNotes.open(box: box, cap: 1, protectedIds: () => notes.writeOrder.toSet());
      await build(withNotes: full).resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia());
      final ObjectId held = full.writeOrder.single;
      final CatalogueIdentityNotes protected = CatalogueIdentityNotes.open(box: box, cap: 1, protectedIds: () => <ObjectId>{held});
      final CatalogueRouteResolution second = await build(withNotes: protected).resolveRoute('norad:48274',
          snapshot: const CatalogueCandidateSnapshot(
              routeKey: 'norad:48274', name: 'TIANHE', family: ObjectFamily.artificialSatellite, sourceIds: <String>['celestrak_satcat']));
      expect(refused(second), CatalogueRouteProblem.notKept);
      expect(protected.overflowCount, 1);
      expect(protected.readByAlias(const IdentityAlias(namespaceWire: 'norad', text: '48274')), isNull);
      expect(refused(await build(noNotes: true).resolveRoute('norad:48274',
              snapshot: const CatalogueCandidateSnapshot(
                  routeKey: 'norad:48274', name: 'TIANHE', family: ObjectFamily.artificialSatellite, sourceIds: <String>['celestrak_satcat']))),
          CatalogueRouteProblem.notKept);
    });
  });

  group('a canonical identity', () {
    CatalogueCandidateSnapshot portion() => const CatalogueCandidateSnapshot(
        routeKey: _hosted, name: 'NGC 6946', family: ObjectFamily.deepSky, sourceIds: <String>['catalogue_portions']);

    test('the installed catalogue answers first, with no note', () async {
      final CatalogObject listed = _object(_hosted, 'Listed', ObjectFamily.deepSky);
      installed.byId[listed.id] = listed;
      final CatalogueRouteResolved found = resolved(await lookup.resolveRoute(_hosted));
      expect(found.found.object.displayName, 'Listed');
      expect(found.noteOnly, isFalse);
    });

    test('a published identity chosen from a portion is kept unchanged under a validated note', () async {
      expect(refused(await lookup.resolveRoute(_hosted)), CatalogueRouteProblem.noNote, reason: 'no note and no candidate');
      final CatalogueRouteResolved found = resolved(await lookup.resolveRoute(_hosted, snapshot: portion()));
      expect(found.found.object.id, ObjectId.parse(_hosted), reason: 'the published ID is never replaced');
      expect(found.found.object.displayName, 'NGC 6946');
      expect(found.found.object.family, ObjectFamily.deepSky);
      expect(notes.read(ObjectId.parse(_hosted))!.name, 'NGC 6946');
      // Offline and cold: the note alone opens it.
      final CatalogueRouteResolved cold = resolved(await build(withNotes: CatalogueIdentityNotes.open(box: box)).resolveRoute(_hosted));
      expect(cold.found.object.displayName, 'NGC 6946');
      expect(cold.noteOnly, isTrue);
    });

    test('a device identity is never rebuilt from a candidate: its provider alias is what makes a note valid', () async {
      final ObjectId device = ObjectId.parse('4A1B2C3D4E5F6');
      expect(device.scope, ObjectIdScope.device);
      final CatalogueRouteResolution r = await lookup.resolveRoute(device.value,
          snapshot: CatalogueCandidateSnapshot(routeKey: device.value, name: 'X', family: ObjectFamily.star, sourceIds: const <String>['s']));
      expect(refused(r), CatalogueRouteProblem.noNote);
      expect(notes.writeOrder, isEmpty);
    });

    test('a refused write is the typed cache refusal and writes nothing', () async {
      final CatalogueIdentityNotes full = CatalogueIdentityNotes.open(box: box, cap: 1, protectedIds: () => <ObjectId>{ObjectId.parse('1A1B2C3D4E5F6')});
      await full.write(IdentityRecord.tryCreate(id: ObjectId.parse('1A1B2C3D4E5F6'), family: ObjectFamily.star, name: 'Held')!);
      expect(refused(await build(withNotes: full).resolveRoute(_hosted, snapshot: portion())), CatalogueRouteProblem.notKept);
      expect(full.read(ObjectId.parse(_hosted)), isNull);
    });

    test('the permanent redirects are followed through the note, and a retired identity is not an object', () async {
      final ObjectId merged = ObjectId.parse(_hosted);
      await lookup.resolveRoute(_hosted, snapshot: portion());
      final ObjectId survivor = ObjectId.parse('0Q4F8K2V9XMT1');
      redirects.links[merged] = MergedInto(survivor);
      installed.byId[survivor] = _object(survivor.value, 'NGC 6946 survivor', ObjectFamily.deepSky);
      final CatalogLookup viaSurvivor = await build().resolveId(survivor);
      expect(viaSurvivor, isA<CatalogResolved>());
      redirects.links[merged] = const Retired('withdrawn');
      expect(refused(await build().resolveRoute(_hosted)), CatalogueRouteProblem.redirectUnreadable);
    });
  });

  group('resolveId and resolveAlias', () {
    test('answer the installed catalogue first and then a note, for every family', () async {
      await lookup.resolveRoute('norad:48274',
          snapshot: const CatalogueCandidateSnapshot(
              routeKey: 'norad:48274', name: 'TIANHE', family: ObjectFamily.artificialSatellite, sourceIds: <String>['celestrak_satcat']));
      await lookup.resolveRoute('gaia_dr3:4472832130942575872', snapshot: _gaia());
      for (final ObjectId id in notes.writeOrder) {
        final CatalogLookup found = await lookup.resolveId(id);
        expect(found, isA<CatalogResolved>(), reason: 'a note of any family answers');
        expect((found as CatalogResolved).provenance, CatalogueSavedIdentityLookup.noteProvenance);
        expect(found.object.aliases, isNotEmpty);
      }
      final NamespacedAlias norad = NamespacedAlias.tryCreate(
          namespaceWire: 'norad', text: '48274', key: '48274', normaliserVersion: 'alias-1')!;
      expect(await lookup.resolveAlias(norad), isA<CatalogResolved>());
      expect(await lookup.resolveId(ObjectId.parse('0A1B2C3D4E5F6')), isA<CatalogNotFound>(), reason: 'an unknown ID stays a miss');
    });
  });
}
