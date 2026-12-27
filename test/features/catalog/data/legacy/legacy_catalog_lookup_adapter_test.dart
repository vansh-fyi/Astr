// Tests for LegacyCatalogLookupAdapter (plan 12-10, D-09, D-11, D-12, D-13).
//
// Task 1 covers the tracer: the approved ledger identifies the bundled seed's
// Sirius and the adapter resolves it through the real CatalogRepositoryImpl.
// Task 2 covers the exhaustive Availability and FailureReason mapping and the
// derived capability set of every seed object.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

NamespacedAlias _alias(AliasNamespace namespace, String key) =>
    NamespacedAlias.tryCreate(namespaceWire: namespace.wire, text: key, key: key, normaliserVersion: 'legacy-1')!;

bool _hasAlias(CatalogObject object, AliasNamespace namespace, String key) =>
    object.aliases.any((NamespacedAlias a) => a.namespace == namespace && a.key == key);

/// A repository whose getObjectData answers a prepared envelope and counts calls.
/// The other methods are not used by the adapter.
class FakeCatalogRepository implements ICatalogRepository {
  FakeCatalogRepository(this.envelope);

  DataEnvelope<CelestialObject> envelope;
  final List<String> requested = <String>[];

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async {
    requested.add(id);
    return envelope;
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) => throw UnsupportedError('getObjectsByType');

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) => throw UnsupportedError('getObjectById');

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() => throw UnsupportedError('getAllObjects');
}

const Provenance _seedProvenance = Provenance(provider: 'bundled-seed', schemaVersion: 1);

const CelestialObject _sirius = CelestialObject(
  id: 'sirius',
  name: 'Sirius',
  type: CelestialType.star,
  iconPath: 'assets/icons/stars/sirius.webp',
  magnitude: -1.46,
  ra: 101.287,
  dec: -16.716,
);

DataEnvelope<CelestialObject> _withPayload(Availability availability) =>
    DataEnvelope<CelestialObject>(availability: availability, payload: _sirius, provenance: _seedProvenance);

DataEnvelope<CelestialObject> _noPayload(Availability availability, {FailureReason? reason}) =>
    DataEnvelope<CelestialObject>(availability: availability, provenance: _seedProvenance, reason: reason, message: 'prepared');

void main() {
  late LegacyCatalogLookupAdapter adapter;
  late ObjectId siriusId;

  setUp(() {
    adapter = LegacyCatalogLookupAdapter(CatalogRepositoryImpl());
    siriusId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
  });

  group('tracer: sirius through the real seed', () {
    test('resolveAlias on the legacy seed slug resolves to the canonical Sirius', () async {
      final CatalogLookup result = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'sirius'));

      expect(result, isA<CatalogResolved>());
      final CatalogResolved resolved = result as CatalogResolved;
      expect(resolved.object.id, siriusId);
      expect(resolved.object.displayName, 'Sirius');
      expect(resolved.object.family, ObjectFamily.star);
      expect(resolved.object.status, ObjectStatus.active);
      expect(resolved.provenance.provider, 'bundled-seed');
      expect(resolved.freshness, ResolutionFreshness.current);
    });

    test('resolveId with the canonical id returns the same object', () async {
      final CatalogLookup byAlias = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'sirius'));
      final CatalogLookup byId = await adapter.resolveId(siriusId);

      expect(byId, isA<CatalogResolved>());
      expect((byId as CatalogResolved).object, (byAlias as CatalogResolved).object);
    });

    test('the resolved object carries the seed, SQLite and HIP aliases of Sirius', () async {
      final CatalogResolved resolved = await adapter.resolveId(siriusId) as CatalogResolved;

      expect(_hasAlias(resolved.object, AliasNamespace.legacySeed, 'sirius'), isTrue);
      expect(_hasAlias(resolved.object, AliasNamespace.legacySqliteStar, '1'), isTrue);
      expect(_hasAlias(resolved.object, AliasNamespace.hip, '32349'), isTrue);
    });
  });

  group('Availability mapping (D-11)', () {
    Future<CatalogLookup> resolveWith(DataEnvelope<CelestialObject> envelope) =>
        LegacyCatalogLookupAdapter(FakeCatalogRepository(envelope)).resolveId(siriusId);

    test('available gives a current CatalogResolved', () async {
      final CatalogLookup result = await resolveWith(_withPayload(Availability.available));

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).freshness, ResolutionFreshness.current);
    });

    test('partial with a payload gives a partial CatalogResolved', () async {
      final CatalogLookup result = await resolveWith(_withPayload(Availability.partial));

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).freshness, ResolutionFreshness.partial);
    });

    test('stale gives a stale CatalogResolved', () async {
      final CatalogLookup result = await resolveWith(_withPayload(Availability.stale));

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).freshness, ResolutionFreshness.stale);
    });

    test('missingCoverage gives CatalogNotFound with an incomplete scope, never a confirmed miss', () async {
      final CatalogLookup result = await resolveWith(_noPayload(Availability.missingCoverage));

      expect(result, isA<CatalogNotFound>());
      final CatalogNotFound notFound = result as CatalogNotFound;
      expect(notFound.scope.complete, isFalse);
      expect(notFound.isConfirmedMiss, isFalse);
      expect(notFound.scope.sourceReleases, <String>{'bundled-seed-v1'});
    });

    test('confirmedAbsence gives CatalogNotFound with a complete scope', () async {
      final CatalogLookup result = await resolveWith(_noPayload(Availability.confirmedAbsence));

      expect(result, isA<CatalogNotFound>());
      final CatalogNotFound notFound = result as CatalogNotFound;
      expect(notFound.scope.complete, isTrue);
      expect(notFound.isConfirmedMiss, isTrue);
      expect(notFound.scope.sourceReleases, <String>{'bundled-seed-v1'});
    });

    test('unavailable gives CatalogUnavailable carrying the envelope reason and message', () async {
      final CatalogLookup result = await resolveWith(const DataEnvelope<CelestialObject>.failed(FailureReason.timeout, message: 'slow'));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.timeout);
      expect(result.message, 'slow');
    });

    test('corrupt gives CatalogUnavailable(malformedResponse)', () async {
      final CatalogLookup result = await resolveWith(_noPayload(Availability.corrupt, reason: FailureReason.malformedResponse));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });

    test('corrupt without any reason still gives CatalogUnavailable(malformedResponse)', () async {
      final CatalogLookup result = await resolveWith(_noPayload(Availability.corrupt));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });

    for (final FailureReason reason in FailureReason.values) {
      test('an unavailable envelope with ${reason.name} keeps that reason and is never CatalogNotFound', () async {
        final CatalogLookup result = await resolveWith(DataEnvelope<CelestialObject>.failed(reason));

        expect(result, isNot(isA<CatalogNotFound>()));
        expect(result, isA<CatalogUnavailable>());
        expect((result as CatalogUnavailable).reason, reason);
      });
    }

    for (final Availability availability in <Availability>[Availability.available, Availability.partial, Availability.stale]) {
      test('${availability.name} without a payload gives CatalogUnavailable, never CatalogNotFound', () async {
        final CatalogLookup result = await resolveWith(DataEnvelope<CelestialObject>.failed(FailureReason.providerUnavailable, availability: availability));

        expect(result, isNot(isA<CatalogNotFound>()));
        expect(result, isA<CatalogUnavailable>());
      });
    }

    test('resolveAlias maps through the same Availability switch', () async {
      final CatalogLookup result = await LegacyCatalogLookupAdapter(FakeCatalogRepository(_noPayload(Availability.confirmedAbsence)))
          .resolveAlias(_alias(AliasNamespace.legacySeed, 'sirius'));

      expect(result, isA<CatalogNotFound>());
      expect((result as CatalogNotFound).isConfirmedMiss, isTrue);
    });
  });

  group('misses the table can state without asking the repository', () {
    test('pluto (a dashboard object id the seed does not list) is an incomplete miss from the real seed', () async {
      final CatalogLookup result = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'pluto'));

      expect(result, isA<CatalogNotFound>());
      final CatalogNotFound notFound = result as CatalogNotFound;
      expect(notFound.isConfirmedMiss, isFalse);
      expect(notFound.scope.complete, isFalse);
    });

    test('Polaris resolves its identity but has no seed slug: incomplete miss, repository not called', () async {
      final FakeCatalogRepository repository = FakeCatalogRepository(_withPayload(Availability.available));
      final ObjectId polaris = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySqliteStar, '4')!;

      final CatalogLookup result = await LegacyCatalogLookupAdapter(repository).resolveId(polaris);

      expect(result, isA<CatalogNotFound>());
      final CatalogNotFound notFound = result as CatalogNotFound;
      expect(notFound.scope.complete, isFalse);
      expect(notFound.isConfirmedMiss, isFalse);
      expect(notFound.scope.sourceReleases, <String>{'bundled-seed-v1'});
      expect(repository.requested, isEmpty);
    });

    test('an alias the table does not hold is an incomplete miss, repository not called', () async {
      final FakeCatalogRepository repository = FakeCatalogRepository(_withPayload(Availability.available));

      final CatalogLookup result = await LegacyCatalogLookupAdapter(repository).resolveAlias(_alias(AliasNamespace.legacySeed, 'no-such-object'));

      expect(result, isA<CatalogNotFound>());
      expect((result as CatalogNotFound).isConfirmedMiss, isFalse);
      expect(repository.requested, isEmpty);
    });

    test('an id the ledger never minted is an incomplete miss, repository not called', () async {
      final FakeCatalogRepository repository = FakeCatalogRepository(_withPayload(Availability.available));

      final CatalogLookup result = await LegacyCatalogLookupAdapter(repository).resolveId(ObjectId.parse('0ZZZZZZZZZZZZ'));

      expect(result, isA<CatalogNotFound>());
      expect((result as CatalogNotFound).isConfirmedMiss, isFalse);
      expect(repository.requested, isEmpty);
    });

    test('the same key in another namespace is not the seed slug', () async {
      final CatalogLookup result = await adapter.resolveAlias(_alias(AliasNamespace.hip, 'sirius'));

      expect(result, isA<CatalogNotFound>());
    });
  });

  group('derived capabilities for the 138 seed objects (D-12)', () {
    const Set<String> ephemerisBodies = <String>{'sun', 'moon', 'mercury', 'venus', 'mars', 'jupiter', 'saturn', 'uranus', 'neptune'};

    test('every seed object follows the capability rule', () async {
      final List<CelestialObject> seed = (await CatalogRepositoryImpl().getAllObjects()).getOrElse((Failure _) => <CelestialObject>[]);
      expect(seed, hasLength(138));

      for (final CelestialObject source in seed) {
        final CatalogLookup result = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, source.id));
        expect(result, isA<CatalogResolved>(), reason: source.id);
        final CatalogObject object = (result as CatalogResolved).object;
        final ObjectCapabilities capabilities = object.capabilities;
        final bool ephemeris = ephemerisBodies.contains(source.id);
        final bool constellation = source.type == CelestialType.constellation;

        // A man-made satellite has neither a stored direction nor an ephemeris body: nothing is computed for it from
        // the seed, and its position is unsupported with the reason "no position".
        if (source.type == CelestialType.satellite && !ephemeris) {
          for (final ObjectCapability capability in <ObjectCapability>[ObjectCapability.position, ObjectCapability.riseSet]) {
            expect(capabilities.statusOf(capability), isA<CapabilityUnsupported>(), reason: '${source.id} ${capability.name}');
          }
          continue;
        }

        // Position and rise/set: every other seed object has a direction or an ephemeris body.
        for (final ObjectCapability capability in <ObjectCapability>[ObjectCapability.position, ObjectCapability.riseSet]) {
          final CapabilityStatus status = capabilities.statusOf(capability);
          expect(status, isA<CapabilitySupported>(), reason: '${source.id} ${capability.name}');
          final ValidityLimit validity = (status as CapabilitySupported).validity;
          expect(validity.isEmpty, isFalse, reason: '${source.id} ${capability.name}');
          if (constellation) {
            expect(validity.note, 'centre point only', reason: source.id);
          } else if (!ephemeris) {
            expect(validity.note, 'direction as stated by the bundled seed', reason: source.id);
          }
        }

        // Photometry follows the seed magnitude.
        final CapabilityStatus photometry = capabilities.statusOf(ObjectCapability.photometry);
        if (source.magnitude != null) {
          expect(photometry, isA<CapabilitySupported>(), reason: source.id);
          expect((photometry as CapabilitySupported).validity.note, 'visual magnitude from the bundled seed', reason: source.id);
        } else {
          expect(photometry, const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry), reason: source.id);
        }

        // No seed object has an orbit solution.
        expect(capabilities.statusOf(ObjectCapability.orbit), const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution), reason: source.id);

        // Observing window needs position and photometry.
        final CapabilityStatus window = capabilities.statusOf(ObjectCapability.observingWindow);
        if (source.magnitude != null) {
          expect(window, isA<CapabilitySupported>(), reason: source.id);
        } else {
          expect(window, const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry), reason: source.id);
        }
      }
    });

    test('the constellations lack photometry and so an observing window', () async {
      final CatalogResolved orion = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'orion')) as CatalogResolved;

      expect(orion.object.family, ObjectFamily.constellation);
      expect(orion.object.capabilities.statusOf(ObjectCapability.photometry), isA<CapabilityUnsupported>());
      expect(orion.object.capabilities.statusOf(ObjectCapability.observingWindow), isA<CapabilityUnsupported>());
    });

    test('an object with no direction and no ephemeris has position unsupported with noPosition, and the window follows', () async {
      const CelestialObject bare = CelestialObject(id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: 'x', magnitude: 1);
      final FakeCatalogRepository repository = FakeCatalogRepository(
        const DataEnvelope<CelestialObject>(availability: Availability.available, payload: bare, provenance: _seedProvenance),
      );

      final CatalogResolved resolved = await LegacyCatalogLookupAdapter(repository).resolveId(siriusId) as CatalogResolved;

      expect(resolved.object.capabilities.statusOf(ObjectCapability.position), const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition));
      expect(resolved.object.capabilities.statusOf(ObjectCapability.riseSet), const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition));
      expect(resolved.object.capabilities.statusOf(ObjectCapability.observingWindow), const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition));
    });
  });
}
