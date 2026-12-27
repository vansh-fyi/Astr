import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/src/either.dart';

void main() {
  late CatalogRepositoryImpl repository;

  setUp(() {
    repository = CatalogRepositoryImpl();
  });

  group('CatalogRepositoryImpl', () {
    test('getObjectsByType returns correct planets', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.planet);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 7); // Mercury to Neptune (Moon is CelestialType.satellite)
          expect(objects.every((CelestialObject obj) => obj.type == CelestialType.planet), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Mars'), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Jupiter'), true);
        },
      );
    });

    test('getObjectsByType returns correct stars', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.star);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 11); // Top 10 stars + Sun
          expect(objects.every((CelestialObject obj) => obj.type == CelestialType.star), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Sirius'), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Vega'), true);
        },
      );
    });

    test('getObjectsByType returns correct constellations', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.constellation);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 88); // every IAU constellation
          expect(objects.every((CelestialObject obj) => obj.type == CelestialType.constellation), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Orion'), true);
          expect(objects.any((CelestialObject obj) => obj.name == 'Ursa Major'), true);
        },
      );
    });

    test('getObjectsByType returns correct galaxies', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.galaxy);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 9); // Andromeda plus eight more
          expect(objects.first.name, contains('Andromeda'));
        },
      );
    });

    test('getObjectsByType returns correct nebulae', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.nebula);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 9); // Orion Nebula plus eight more
          expect(objects.first.name, contains('Orion Nebula'));
        },
      );
    });

    test('getObjectsByType returns correct clusters', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getObjectsByType(CelestialType.cluster);

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          expect(objects.length, 9); // Pleiades plus eight more
          expect(objects.first.name, contains('Pleiades'));
        },
      );
    });

    test('getObjectById returns correct object', () async {
      // Act
      final Either<Failure, CelestialObject> result = await repository.getObjectById('mars');

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (CelestialObject object) {
          expect(object.id, 'mars');
          expect(object.name, 'Mars');
          expect(object.type, CelestialType.planet);
        },
      );
    });

    test('getObjectById returns failure for non-existent object', () async {
      // Act
      final Either<Failure, CelestialObject> result = await repository.getObjectById('nonexistent');

      // Assert
      result.fold(
        (Failure failure) {
          expect(failure.message, contains('not found'));
        },
        (CelestialObject object) => fail('Expected Left but got Right'),
      );
    });

    test('getAllObjects returns complete catalog', () async {
      // Act
      final Either<Failure, List<CelestialObject>> result = await repository.getAllObjects();

      // Assert
      result.fold(
        (Failure failure) => fail('Expected Right but got Left: ${failure.message}'),
        (List<CelestialObject> objects) {
          // 2 (Sun/Moon) + 7 planets + 10 stars + 88 constellations + 9 galaxies + 9 nebulae + 9 clusters + 4 satellites = 138
          expect(objects.length, 138);
        },
      );
    });

    test('Constellations should have RA/Dec coordinates', () async {
      final Either<Failure, CelestialObject> result = await repository.getObjectById('orion');
      result.fold(
        (Failure failure) => fail('Expected Right'),
        (CelestialObject orion) {
          expect(orion.ra, isNotNull);
          expect(orion.dec, isNotNull);
        },
      );
    });
  });

  // getObjectData keeps what a lookup actually established. A miss in the
  // bundled seed (a small starter set) is missing coverage, never proof that
  // the object is absent from the wider catalogue; transport and corrupt data
  // are never "not found".
  group('getObjectData', () {
    const CelestialObject vega = CelestialObject(
        id: 'vega', name: 'Vega', type: CelestialType.star, iconPath: '', ra: 279.234, dec: 38.784);

    test('a seed object is available with the seed provenance', () async {
      final DataEnvelope<CelestialObject> envelope = await repository.getObjectData('mars');
      expect(envelope.availability, Availability.available);
      expect(envelope.payload?.id, 'mars');
      expect(envelope.provenance?.provider, 'bundled-seed');
      expect(envelope.reason, isNull);
    });

    test('a seed miss is missing coverage, not confirmed absence', () async {
      final DataEnvelope<CelestialObject> envelope = await repository.getObjectData('hd-12345');
      expect(envelope.availability, Availability.missingCoverage);
      expect(envelope.payload, isNull);
      expect(envelope.availability, isNot(Availability.confirmedAbsence));
      expect(envelope.provenance?.provider, 'bundled-seed');
    });

    test('a blank id is an unsupported request', () async {
      final DataEnvelope<CelestialObject> envelope = await repository.getObjectData('  ');
      expect(envelope.availability, Availability.unavailable);
      expect(envelope.reason, FailureReason.unsupportedRequest);
    });

    test('a miss is confirmed absence only when the source is complete', () async {
      final CatalogRepositoryImpl complete = CatalogRepositoryImpl(source: _FakeSource(isComplete: true));
      final CatalogRepositoryImpl partial = CatalogRepositoryImpl(source: _FakeSource());
      expect((await complete.getObjectData('nope')).availability, Availability.confirmedAbsence);
      expect((await partial.getObjectData('nope')).availability, Availability.missingCoverage);
    });

    test('a found object stays available from a complete source', () async {
      final CatalogRepositoryImpl complete = CatalogRepositoryImpl(source: _FakeSource(isComplete: true, objects: <CelestialObject>[vega]));
      final DataEnvelope<CelestialObject> envelope = await complete.getObjectData('vega');
      expect(envelope.availability, Availability.available);
      expect(envelope.payload, vega);
      expect(envelope.provenance?.provider, 'fake-source');
    });

    test('offline and other source failures keep their reason and are not "not found"', () async {
      for (final FailureReason reason in <FailureReason>[FailureReason.offline, FailureReason.timeout, FailureReason.rateLimited]) {
        final CatalogRepositoryImpl repo = CatalogRepositoryImpl(source: _FakeSource(failure: CatalogSourceException(reason, 'down')));
        final DataEnvelope<CelestialObject> envelope = await repo.getObjectData('vega');
        expect(envelope.availability, Availability.unavailable, reason: '$reason');
        expect(envelope.reason, reason);
        expect(envelope.payload, isNull);
        final Either<Failure, CelestialObject> legacy = await repo.getObjectById('vega');
        expect(legacy.fold((Failure f) => f.message, (CelestialObject o) => 'unexpected'), isNot(contains('not found')));
      }
    });

    test('an unexpected source error is unavailable, not "not found"', () async {
      final CatalogRepositoryImpl repo = CatalogRepositoryImpl(source: _FakeSource(failure: StateError('boom')));
      final DataEnvelope<CelestialObject> envelope = await repo.getObjectData('vega');
      expect(envelope.availability, Availability.unavailable);
      expect(envelope.reason, FailureReason.providerUnavailable);
    });

    test('unreadable data is corrupt and never becomes absence', () async {
      final CatalogRepositoryImpl repo = CatalogRepositoryImpl(source: _FakeSource(isComplete: true, failure: const FormatException('bad row')));
      final DataEnvelope<CelestialObject> envelope = await repo.getObjectData('vega');
      expect(envelope.availability, Availability.corrupt);
      expect(envelope.reason, FailureReason.malformedResponse);
      expect(envelope.payload, isNull);
      final Either<Failure, CelestialObject> legacy = await repo.getObjectById('vega');
      expect(legacy.fold((Failure f) => f, (CelestialObject o) => null), isA<DatabaseFailure>());
    });

    test('a payload that is not the requested object is corrupt', () async {
      final CatalogRepositoryImpl wrongId = CatalogRepositoryImpl(source: _FakeSource(returns: vega));
      final DataEnvelope<CelestialObject> envelope = await wrongId.getObjectData('sirius');
      expect(envelope.availability, Availability.corrupt);
      expect(envelope.payload, isNull);
      const CelestialObject nameless = CelestialObject(id: 'x', name: ' ', type: CelestialType.star, iconPath: '');
      final CatalogRepositoryImpl blank = CatalogRepositoryImpl(source: _FakeSource(returns: nameless));
      expect((await blank.getObjectData('x')).availability, Availability.corrupt);
    });

    test('the legacy getObjectById still reports a seed miss as not found', () async {
      final Either<Failure, CelestialObject> result = await repository.getObjectById('hd-12345');
      expect(result.fold((Failure f) => f.message, (CelestialObject o) => 'unexpected'), contains('not found'));
    });
  });
}

/// A catalogue source the test scripts: [objects] it lists, whether a miss is
/// [isComplete] evidence, an optional [failure] it throws and an optional
/// object it [returns] for any id.
class _FakeSource implements CatalogObjectSource {
  _FakeSource({this.isComplete = false, this.objects = const <CelestialObject>[], this.failure, this.returns});

  @override
  final bool isComplete;
  final List<CelestialObject> objects;
  final Object? failure;
  final CelestialObject? returns;

  @override
  String get provider => 'fake-source';

  @override
  int get schemaVersion => 1;

  @override
  Future<CelestialObject?> find(String id) async {
    if (failure != null) throw failure!;
    if (returns != null) return returns;
    for (final CelestialObject o in objects) {
      if (o.id == id) return o;
    }
    return null;
  }
}
