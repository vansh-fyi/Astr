import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/data_layer/models/zone_release.dart';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/repositories/light_pollution_repository.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/repositories/cached_zone_repository.dart';
import 'package:astr/features/data_layer/services/h3_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockCachedZoneRepository extends Mock implements CachedZoneRepository {}

class MockH3Service extends Mock implements H3Service {}

void main() {
  late LightPollutionRepository repository;
  late MockCachedZoneRepository mockZoneRepository;
  late MockH3Service mockH3Service;

  const GeoLocation testLocation =
      GeoLocation(latitude: 40.7128, longitude: -74.0060);
  final BigInt testH3Index = BigInt.from(0x882a100d63fffff);

  setUp(() {
    mockZoneRepository = MockCachedZoneRepository();
    mockH3Service = MockH3Service();

    repository = LightPollutionRepository(
      zoneRepository: mockZoneRepository,
      h3Service: mockH3Service,
    );

    // Default: H3 conversion succeeds
    when(() => mockH3Service.latLonToH3(
          testLocation.latitude,
          testLocation.longitude,
          8,
        )).thenReturn(testH3Index);
  });

  DataEnvelope<ZoneData> available(ZoneData data) =>
      DataEnvelope<ZoneData>(availability: Availability.available, payload: data);

  group('getLightPollution', () {
    test('returns LightPollution with zone data from repository', () async {
      // Arrange: Zone data for a lit area (Zone 7)
      final ZoneData zoneData =
          ZoneData(astrZone: 7, radiance: 5.5, sqm: 18.2);
      when(() => mockZoneRepository.getZone(testH3Index))
          .thenAnswer((_) async => available(zoneData));

      // Act
      final Either<Failure, LightPollution> result =
          await repository.getLightPollution(testLocation);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (Failure failure) =>
            fail('Expected Right, got Left: ${failure.message}'),
        (LightPollution lp) {
          expect(lp.visibilityIndex, 7);
          expect(lp.radiance, 5.5);
          expect(lp.mpsas, 18.2);
          expect(lp.source, LightPollutionSource.precise);
        },
      );

      verify(() => mockH3Service.latLonToH3(
            testLocation.latitude,
            testLocation.longitude,
            8,
          )).called(1);
      verify(() => mockZoneRepository.getZone(testH3Index)).called(1);
    });

    test('returns Zone 1 (estimated) for pristine dark sky locations',
        () async {
      // An explicitly returned Zone 1 measurement is valid data, not an absence.
      final ZoneData pristine =
          ZoneData(astrZone: 1, radiance: 0, sqm: 22);
      when(() => mockZoneRepository.getZone(testH3Index))
          .thenAnswer((_) async => available(pristine));

      // Act
      final Either<Failure, LightPollution> result =
          await repository.getLightPollution(testLocation);

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (Failure failure) =>
            fail('Expected Right, got Left: ${failure.message}'),
        (LightPollution lp) {
          expect(lp.visibilityIndex, 1);
          expect(lp.source, LightPollutionSource.precise);
        },
      );
    });

    test('returns Failure when H3 conversion throws', () async {
      // Arrange
      when(() => mockH3Service.latLonToH3(
            testLocation.latitude,
            testLocation.longitude,
            8,
          )).thenThrow(RangeError('Invalid coordinates'));

      // Act
      final Either<Failure, LightPollution> result =
          await repository.getLightPollution(testLocation);

      // Assert
      expect(result.isLeft(), true);
    });

    test('returns Failure when zone data is unavailable', () async {
      when(() => mockZoneRepository.getZone(testH3Index))
          .thenAnswer((_) async => const DataEnvelope<ZoneData>.failed(FailureReason.timeout));

      final Either<Failure, LightPollution> result =
          await repository.getLightPollution(testLocation);

      expect(result.isLeft(), true);
    });
  });

  group('getLightPollutionData', () {
    test('the Zone 1 payload of an absent cell maps like any other zone', () async {
      when(() => mockZoneRepository.getZone(testH3Index)).thenAnswer((_) async =>
          const DataEnvelope<ZoneData>(
              availability: Availability.available, payload: ZoneData(astrZone: 1, radiance: 0, sqm: 22)));

      final DataEnvelope<LightPollution> result = await repository.getLightPollutionData(testLocation);

      expect(result.availability, Availability.available);
      expect(result.payload!.visibilityIndex, 1);
      expect(result.payload!.mpsas, 22.0);
      expect(result.payload!.radiance, 0);
      expect(result.payload!.zone, '1');
    });

    test('uses a ten-zone release ratio and preserves sparse bounds', () async {
      const ZoneRelease release = ZoneRelease(
        id: 'zr-20261209-cal-1',
        schemaVersion: 2,
        modelVersion: ZoneRelease.calibratedTen,
      );
      const ZoneData bright = ZoneData(
        astrZone: 10, radiance: 30, sqm: 17.5, r: 60, release: release,
      );
      when(() => mockZoneRepository.getZone(testH3Index)).thenAnswer((_) async =>
          const DataEnvelope<ZoneData>(availability: Availability.available, payload: bright));
      final LightPollution result = (await repository.getLightPollutionData(testLocation)).payload!;
      expect(result.isAvailable, isTrue);
      expect(result.artificialRatio, 60);
      expect(result.zoneRelease, release);
      expect(result.mpsas, 17.5);

      for (final String model in <String>[ZoneRelease.calibrated, ZoneRelease.calibratedTen]) {
        final ZoneRelease profile = ZoneRelease(id: release.id, schemaVersion: 2, modelVersion: model);
        final ZoneData sparse = ZoneData(astrZone: 1, radiance: null, sqm: null,
            implicit: true, rUpperBound: profile.implicitUpperBound, release: profile);
        when(() => mockZoneRepository.getZone(testH3Index)).thenAnswer((_) async =>
            DataEnvelope<ZoneData>(availability: Availability.available, payload: sparse));
        final LightPollution result = (await repository.getLightPollutionData(testLocation)).payload!;
        expect(result.artificialRatio, 0);
        expect(result.rUpperBound, profile.implicitUpperBound);
        expect(result.radiance, isNull);
        expect(result.mpsas, 22);
      }

      const ZoneData malformed = ZoneData(astrZone: 3, radiance: 30, sqm: 20, release: release);
      when(() => mockZoneRepository.getZone(testH3Index)).thenAnswer((_) async =>
          const DataEnvelope<ZoneData>(availability: Availability.available, payload: malformed));
      expect((await repository.getLightPollutionData(testLocation)).reason, FailureReason.malformedResponse);
      expect(LightPollution.unknown().isAvailable, isFalse);
      expect(LightPollutionRepository.artificialRatioFor(const ZoneData(astrZone: 3, radiance: 30, sqm: 20)),
          AstrZoneScale.legacyRatioFromRadiance(30));
    });

    test('a failed zone lookup passes through with no light pollution value', () async {
      when(() => mockZoneRepository.getZone(testH3Index))
          .thenAnswer((_) async => const DataEnvelope<ZoneData>.failed(FailureReason.timeout));

      final DataEnvelope<LightPollution> result = await repository.getLightPollutionData(testLocation);

      expect(result.payload, isNull);
      expect(result.reason, FailureReason.timeout);
    });

    test('stale zone data stays stale with its provenance', () async {
      const Provenance provenance = Provenance(provider: 'astr-zones-worker', schemaVersion: 1, upstreamId: 'x');
      when(() => mockZoneRepository.getZone(testH3Index)).thenAnswer((_) async => const DataEnvelope<ZoneData>(
          availability: Availability.stale, payload: ZoneData(astrZone: 4, radiance: 1, sqm: 20.5, isStale: true),
          provenance: provenance, reason: FailureReason.offline));

      final DataEnvelope<LightPollution> result = await repository.getLightPollutionData(testLocation);

      expect(result.availability, Availability.stale);
      expect(result.payload!.isStale, isTrue);
      expect(result.provenance, provenance);
      expect(result.reason, FailureReason.offline);
    });

    test('an unconvertible location is an unsupported request', () async {
      when(() => mockH3Service.latLonToH3(testLocation.latitude, testLocation.longitude, 8))
          .thenThrow(RangeError('Invalid coordinates'));

      expect((await repository.getLightPollutionData(testLocation)).reason, FailureReason.unsupportedRequest);
    });
  });
}
