import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:astr/features/data_layer/models/zone_cache_entry.dart';
import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/repositories/cached_zone_repository.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';

class RemoteMock extends Mock implements RemoteZoneService {}
void main() {
  late Directory dir;
  late Box<ZoneCacheEntry> box;
  late RemoteMock remote;
  late CachedZoneRepository repo;
  final BigInt id = BigInt.from(100);
  final DateTime now = DateTime.utc(2026, 10, 11);
  const ZoneData measured = ZoneData(astrZone: 5, ratio: 2, sqm: 20);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('astr-zone-test-'); Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(5)) Hive.registerAdapter(ZoneCacheEntryAdapter());
    box = await Hive.openBox<ZoneCacheEntry>('zones'); remote = RemoteMock();
    repo = CachedZoneRepository(remoteService: remote, cacheBox: box, now: () => now);
  });
  tearDown(() async { await box.close(); await dir.delete(recursive: true); });
  test('uncached null, absent coverage and timeout never produce Zone 1', () async {
    when(() => remote.getZoneData(id)).thenAnswer((_) async => null);
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
    for (final ZoneFailureReason reason in <ZoneFailureReason>[ZoneFailureReason.missingCoverage, ZoneFailureReason.timeout]) {
      when(() => remote.getZoneData(id)).thenThrow(ZoneUnavailable(reason));
      await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
    }
    expect(() => repo.getZoneDataSync(id), throwsA(isA<ZoneUnavailable>())); expect(box.isEmpty, isTrue);
  });
  test('deduplicates requests, persists measurements and reuses fresh data', () async {
    final Completer<ZoneData?> pending = Completer<ZoneData?>();
    when(() => remote.getZoneData(id)).thenAnswer((_) => pending.future);
    final Future<ZoneData> first = repo.getZoneData(id); final Future<ZoneData> second = repo.getZoneData(id);
    pending.complete(measured); await Future.wait(<Future<ZoneData>>[first, second]);
    expect((await repo.getZoneData(id)).astrZone, 5); verify(() => remote.getZoneData(id)).called(1);
    expect(repo.getZoneDataSync(id).fetchedAt, now);
  });
  test('stale fallback retains timestamp and carries stale flag', () async {
    final DateTime old = now.subtract(const Duration(days: 366));
    await box.put('zone_explicit_v1_64', ZoneCacheEntry(h3Index: '64', astrZone: 5, ratio: 2, sqm: 20, fetchedAt: old));
    when(() => remote.getZoneData(id)).thenThrow(const ZoneUnavailable(ZoneFailureReason.timeout));
    final ZoneData result = await repo.getZoneData(id);
    expect(result.isStale, isTrue); expect(result.fetchedAt, old);
  });
  test('legacy cache cannot reintroduce inferred dark cells', () async {
    await box.put('zone_64', ZoneCacheEntry(h3Index: '64', astrZone: 1, ratio: 0, sqm: 22, fetchedAt: now));
    when(() => remote.getZoneData(id)).thenAnswer((_) async => null);
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
  });
  test('invalid cached values cannot become sky data', () async {
    await box.put('zone_explicit_v1_64', ZoneCacheEntry(h3Index: '64', astrZone: 0, ratio: double.nan, sqm: 22, fetchedAt: now));
    when(() => remote.getZoneData(id)).thenAnswer((_) async => null);
    await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>()));
  });
  group('envelope', () {
    test('a measurement is available with release, cell identity and fetch time', () async {
      when(() => remote.getZoneData(id)).thenAnswer((_) async => measured);
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.available);
      expect(result.payload, measured);
      expect(result.provenance!.upstreamId, '64');
      expect(result.provenance!.release, CachedZoneRepository.legacyRelease);
      expect(result.provenance!.fetchedAt, now);
      final DataEnvelope<ZoneData> cached = await repo.getZone(id);
      expect(cached.provenance!.fetchedAt, now);
      verify(() => remote.getZoneData(id)).called(1);
    });
    test('missing coverage is its own state with no payload', () async {
      when(() => remote.getZoneData(id)).thenThrow(const ZoneUnavailable(ZoneFailureReason.missingCoverage));
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.missingCoverage);
      expect(result.payload, isNull);
    });
    final Map<ZoneFailureReason, FailureReason> reasons = <ZoneFailureReason, FailureReason>{
      ZoneFailureReason.timeout: FailureReason.timeout,
      ZoneFailureReason.rateLimited: FailureReason.rateLimited,
      ZoneFailureReason.invalidResponse: FailureReason.malformedResponse,
      ZoneFailureReason.unavailable: FailureReason.providerUnavailable,
    };
    for (final MapEntry<ZoneFailureReason, FailureReason> pair in reasons.entries) {
      test('${pair.key.name} is unavailable with reason ${pair.value.name}', () async {
        when(() => remote.getZoneData(id)).thenThrow(ZoneUnavailable(pair.key));
        final DataEnvelope<ZoneData> result = await repo.getZone(id);
        expect(result.availability, Availability.unavailable);
        expect(result.reason, pair.value);
        await expectLater(repo.getZoneData(id), throwsA(isA<ZoneUnavailable>().having(
            (ZoneUnavailable e) => e.reason, 'reason', pair.key)));
      });
    }
    test('an unexpected transport error is unavailable, not a crash', () async {
      when(() => remote.getZoneData(id)).thenThrow(const SocketException('down'));
      expect((await repo.getZone(id)).reason, FailureReason.providerUnavailable);
    });
    test('an old value stays labelled stale with the refresh failure', () async {
      final DateTime old = now.subtract(const Duration(days: 366));
      await box.put('zone_explicit_v1_64', ZoneCacheEntry(h3Index: '64', astrZone: 5, ratio: 2, sqm: 20, fetchedAt: old));
      when(() => remote.getZoneData(id)).thenThrow(const ZoneUnavailable(ZoneFailureReason.missingCoverage));
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.availability, Availability.stale);
      expect(result.provenance!.fetchedAt, old);
      expect(result.reason, FailureReason.providerUnavailable);
    });
    test('a measurement that cannot be stored is usable but flagged', () async {
      when(() => remote.getZoneData(id)).thenAnswer((_) async => measured);
      await box.close();
      final DataEnvelope<ZoneData> result = await repo.getZone(id);
      expect(result.payload!.persistenceFailed, isTrue);
      expect(result.reason, FailureReason.persistenceFailure);
      box = await Hive.openBox<ZoneCacheEntry>('zones');
    });
  });
}
