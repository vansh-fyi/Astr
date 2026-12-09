import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:astr/features/data_layer/models/zone_cache_entry.dart';
import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_release.dart';
import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/repositories/cached_zone_repository.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';

class RemoteMock extends Mock implements RemoteZoneService {}

void main() {
  late Directory dir;
  late Box<ZoneCacheEntry> box;
  late RemoteMock remote;
  late Box<String> prefs;
  late CachedZoneRepository repo;
  final BigInt id = BigInt.from(100);
  final DateTime now = DateTime.utc(2026, 10, 11);
  DateTime clock = now;
  const ZoneRelease release = ZoneRelease(
      id: CachedZoneRepository.legacyRelease,
      schemaVersion: 2,
      modelVersion: ZoneRelease.legacyThresholds);
  const ZoneData measured =
      ZoneData(astrZone: 5, radiance: 2, sqm: 20, release: release);
  setUp(() async {
    clock = now;
    dir = await Directory.systemTemp.createTemp('astr-zone-test-');
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(ZoneCacheEntryAdapter());
    }
    box = await Hive.openBox<ZoneCacheEntry>('zones');
    remote = RemoteMock();
    prefs = await Hive.openBox<String>('prefs');
    repo = CachedZoneRepository(
        remoteService: remote,
        cacheBox: box,
        prefsBox: prefs,
        now: () => clock);
  });
  tearDown(() async {
    await prefs.close();
    await box.close();
    await dir.delete(recursive: true);
  });
  const ZoneData zoneOne =
      ZoneData(astrZone: 1, radiance: 0, sqm: 22, release: release);
  test('uncached null and every failure kind never produce Zone 1', () async {
    when(() => remote.getReleaseZone(id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.unavailable));
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
    for (final ZoneFailureReason reason in <ZoneFailureReason>[
      ZoneFailureReason.timeout,
      ZoneFailureReason.offline,
      ZoneFailureReason.rateLimited,
      ZoneFailureReason.unavailable,
      ZoneFailureReason.invalidResponse
    ]) {
      clock = clock.add(const Duration(minutes: 3));
      when(() => remote.getReleaseZone(id)).thenThrow(ZoneUnavailable(reason));
      await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
    }
    expect(() => repo.getZoneDataSync(id), throwsA(isA<ZoneUnavailable>()));
    expect(box.isEmpty, isTrue);
  });
  test('deduplicates requests, persists measurements and reuses fresh data',
      () async {
    final Completer<ZoneData> pending = Completer<ZoneData>();
    when(() => remote.getReleaseZone(id)).thenAnswer((_) => pending.future);
    final Future<ZoneData> first = repo.getZoneData(id);
    final Future<ZoneData> second = repo.getZoneData(id);
    pending.complete(measured);
    await Future.wait(<Future<ZoneData>>[first, second]);
    expect((await repo.getZoneData(id)).astrZone, 5);
    verify(() => remote.getReleaseZone(id)).called(1);
    expect(repo.getZoneDataSync(id).fetchedAt, now);
  });
  test('stale fallback retains timestamp and carries stale flag', () async {
    final DateTime old = now.subtract(const Duration(days: 366));
    await box.put(
        'zone_explicit_v1_64',
        ZoneCacheEntry(
            h3Index: '64', astrZone: 5, radiance: 2, sqm: 20, fetchedAt: old));
    when(() => remote.getReleaseZone(id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.timeout));
    final ZoneData result = await repo.getZoneData(id);
    expect(result.isStale, isTrue);
    expect(result.fetchedAt, old);
  });
  test('legacy cache cannot reintroduce inferred dark cells', () async {
    await box.put(
        'zone_64',
        ZoneCacheEntry(
            h3Index: '64', astrZone: 1, radiance: 0, sqm: 22, fetchedAt: now));
    when(() => remote.getReleaseZone(id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.unavailable));
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
  });
  test('invalid cached values cannot become sky data', () async {
    await box.put(
        'zone_explicit_v1_64',
        ZoneCacheEntry(
            h3Index: '64',
            astrZone: 0,
            radiance: double.nan,
            sqm: 22,
            fetchedAt: now));
    when(() => remote.getReleaseZone(id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.unavailable));
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
  });
  group('envelope', () {
    test(
        'a measurement is available with release, cell identity and fetch time',
        () async {
      when(() => remote.getReleaseZone(id)).thenAnswer((_) async => measured);
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.available);
      expect(result.payload, measured);
      expect(result.provenance!.upstreamId, '64');
      expect(result.provenance!.release, CachedZoneRepository.legacyRelease);
      expect(result.provenance!.fetchedAt, now);
      final DataEnvelope<ZoneData> cached = await repo.getZone(id);
      expect(cached.provenance!.fetchedAt, now);
      verify(() => remote.getReleaseZone(id)).called(1);
    });
    test(
        'an absent cell is available Zone 1 with provenance, persisted like any answer',
        () async {
      when(() => remote.getReleaseZone(id)).thenAnswer((_) async => zoneOne);
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.available);
      expect(result.payload!.astrZone, 1);
      expect(result.payload!.radiance, 0);
      expect(result.payload!.sqm, 22.0);
      expect(result.payload!.fetchedAt, now);
      expect(result.provenance!.upstreamId, '64');
      expect(result.provenance!.fetchedAt, now);
      expect(result.reason, isNull);
      expect(box.get('zone_legacy-unversioned_64')!.astrZone, 1);
      // A second read comes from the cache, not from another request.
      expect((await repo.getZone(id)).payload!.astrZone, 1);
      verify(() => remote.getReleaseZone(id)).called(1);
    });
    test(
        'a transport failure with no cached entry stays a failed envelope, never Zone 1',
        () async {
      for (final ZoneFailureReason reason in <ZoneFailureReason>[
        ZoneFailureReason.timeout,
        ZoneFailureReason.offline,
        ZoneFailureReason.unavailable
      ]) {
        clock = clock.add(const Duration(minutes: 3));
        when(() => remote.getReleaseZone(id))
            .thenThrow(ZoneUnavailable(reason));
        final DataEnvelope<ZoneData> result = await repo.getZone(id);
        expect(result.availability, Availability.unavailable);
        expect(result.payload, isNull);
      }
      expect(box.isEmpty, isTrue);
    });
    final Map<ZoneFailureReason, FailureReason> reasons =
        <ZoneFailureReason, FailureReason>{
      ZoneFailureReason.timeout: FailureReason.timeout,
      ZoneFailureReason.offline: FailureReason.offline,
      ZoneFailureReason.rateLimited: FailureReason.rateLimited,
      ZoneFailureReason.invalidResponse: FailureReason.malformedResponse,
      ZoneFailureReason.unavailable: FailureReason.providerUnavailable,
    };
    for (final MapEntry<ZoneFailureReason, FailureReason> pair
        in reasons.entries) {
      test('${pair.key.name} is unavailable with reason ${pair.value.name}',
          () async {
        when(() => remote.getReleaseZone(id))
            .thenThrow(ZoneUnavailable(pair.key));
        final DataEnvelope<ZoneData> result = await repo.getZone(id);
        expect(result.availability, Availability.unavailable);
        expect(result.reason, pair.value);
        clock = clock.add(const Duration(minutes: 3));
        await expectLater(
            repo.getZoneData(id),
            throwsA(isA<ZoneUnavailable>()
                .having((ZoneUnavailable e) => e.reason, 'reason', pair.key)));
      });
    }
    test('an unexpected transport error is unavailable, not a crash', () async {
      when(() => remote.getReleaseZone(id))
          .thenThrow(const SocketException('down'));
      expect(
          (await repo.getZone(id)).reason, FailureReason.providerUnavailable);
    });
    test('an old value stays labelled stale with the refresh failure',
        () async {
      final DateTime old = now.subtract(const Duration(days: 366));
      await box.put(
          'zone_explicit_v1_64',
          ZoneCacheEntry(
              h3Index: '64',
              astrZone: 5,
              radiance: 2,
              sqm: 20,
              fetchedAt: old));
      when(() => remote.getReleaseZone(id))
          .thenThrow(const ZoneUnavailable(ZoneFailureReason.unavailable));
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.stale);
      expect(result.provenance!.fetchedAt, old);
      expect(result.reason, FailureReason.providerUnavailable);
    });
    test('a measurement that cannot be stored is usable but flagged', () async {
      when(() => remote.getReleaseZone(id)).thenAnswer((_) async => measured);
      await box.close();
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.payload!.persistenceFailed, isTrue);
      expect(result.reason, FailureReason.persistenceFailure);
      box = await Hive.openBox<ZoneCacheEntry>('zones');
    });
  });
}
