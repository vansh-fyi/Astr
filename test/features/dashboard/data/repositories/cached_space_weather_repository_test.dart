// CachedSpaceWeatherRepository (NSKY-03, D-22, D-25, T-14.1-09, T-14.1-10): a global flux cache with
// a 24 hour refresh, a 30 day maximum age, one in-flight request, backoff by failure class, late
// writes discarded, a failure that never replaces the previous good value and per-entry corruption
// isolation. Fake clock and a mock source only; nothing here touches a network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_space_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/repositories/i_space_weather_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';

class SourceMock extends Mock implements ISpaceWeatherSource {}

/// A box whose writes can be made to fail, delegating everything else to a real box.
class FlakyBox extends Fake implements Box<WeatherCacheEntry> {
  FlakyBox(this.inner);
  final Box<WeatherCacheEntry> inner;
  bool failPuts = false;

  @override
  WeatherCacheEntry? get(dynamic key, {WeatherCacheEntry? defaultValue}) => inner.get(key, defaultValue: defaultValue);

  @override
  Future<void> put(dynamic key, WeatherCacheEntry value) async {
    if (failPuts) throw HiveError('disk full');
    await inner.put(key, value);
  }

  @override
  Future<void> delete(dynamic key) => inner.delete(key);

  @override
  Iterable<dynamic> get keys => inner.keys;
}

void main() {
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late FlakyBox flaky;
  late CachedSpaceWeatherRepository repo;
  late SourceMock source;
  late DateTime now;
  int calls = 0;
  final DateTime t0 = DateTime.utc(2026, 12, 12, 6);

  /// Thirty daily values of [sfu], ending the evening before [t0].
  SolarFlux30Day series(double sfu, {int days = 30}) => SolarFlux30Day(<SolarFluxDay>[
        for (int i = 0; i < days; i++)
          SolarFluxDay(time: DateTime.utc(2026, 12, 11, 20).subtract(Duration(days: days - 1 - i)), sfu: sfu),
      ]);
  final SolarFlux30Day a = series(100);
  final SolarFlux30Day b = series(150);
  final SolarFlux30Day c = series(80);

  DataEnvelope<SolarFlux30Day> ok(SolarFlux30Day s) => DataEnvelope<SolarFlux30Day>(
        availability: Availability.available,
        payload: s,
        provenance: const Provenance(provider: 'noaa-swpc', schemaVersion: 1, modelVersion: '10cm-flux-30-day'),
      );
  DataEnvelope<SolarFlux30Day> failed(FailureReason reason) => DataEnvelope<SolarFlux30Day>.failed(reason);

  /// Scripts the source's next answers and counts every request it receives.
  void stub(Future<DataEnvelope<SolarFlux30Day>> Function() build) =>
      when(() => source.fetchSolarFlux30Day()).thenAnswer((_) {
        calls++;
        return build();
      });
  void answer(DataEnvelope<SolarFlux30Day> Function() build) => stub(() async => build());
  int requests() => calls;

  CachedSpaceWeatherRepository build([Box<WeatherCacheEntry>? over]) =>
      CachedSpaceWeatherRepository(inner: source, cacheBox: over ?? box, now: () => now);

  Map<String, dynamic> stored() =>
      jsonDecode(box.get(CachedSpaceWeatherRepository.fluxKey)!.jsonData) as Map<String, dynamic>;
  Future<void> rewrite(void Function(Map<String, dynamic>) change) async {
    final WeatherCacheEntry entry = box.get(CachedSpaceWeatherRepository.fluxKey)!;
    final Map<String, dynamic> data = jsonDecode(entry.jsonData) as Map<String, dynamic>;
    change(data);
    await box.put(
      CachedSpaceWeatherRepository.fluxKey,
      WeatherCacheEntry(
        h3Index: entry.h3Index,
        date: entry.date,
        jsonData: jsonEncode(data),
        fetchedAt: entry.fetchedAt,
        cacheKey: entry.cacheKey,
      ),
    );
  }

  setUp(() async {
    now = t0;
    calls = 0;
    directory = await Directory.systemTemp.createTemp('astr-sw-test-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('spaceWeatherCache');
    flaky = FlakyBox(box);
    source = SourceMock();
    answer(() => ok(a));
    repo = build();
  });
  tearDown(() async {
    repo.dispose();
    if (box.isOpen) await box.close();
    await directory.delete(recursive: true);
  });

  group('cadence constants', () {
    test('a refresh is due after 24 h and a value is unusable after 30 d, both proposals', () {
      expect(CachedSpaceWeatherRepository.fluxRefreshInterval, const Duration(hours: 24));
      expect(CachedSpaceWeatherRepository.fluxMaxAge, const Duration(days: 30));
      expect(CachedSpaceWeatherRepository.fluxKey, 'flux_30_day');
    });
  });

  group('the planetary Kp cache', () {
    const String key = 'kp_forecast';
    KpForecast forecast(double value) => KpForecast(<KpBin>[
          for (int i = 0; i < 40; i++)
            KpBin(start: t0.add(Duration(hours: 3 * i)), kp: value, status: KpStatus.predicted),
        ]);
    DataEnvelope<KpForecast> okKp(double value) =>
        DataEnvelope<KpForecast>(availability: Availability.available, payload: forecast(value));
    void scriptKp(Future<DataEnvelope<KpForecast>> Function() build) =>
        when(() => source.fetchKpForecast()).thenAnswer((_) => build());

    test('serves Kp before 60 minutes and refreshes exactly at the age boundary', () async {
      int kpRequests = 0;
      scriptKp(() async => okKp(++kpRequests == 1 ? 2.33 : 3.67));
      final DataEnvelope<KpForecast> first = await repo.getKpForecast();
      expect(first.payload, forecast(2.33));
      expect(first.provenance?.fetchedAt, t0);
      expect(box.keys, <String>[key]);
      expect(box.get(key)?.h3Index, 'global');

      now = t0.add(const Duration(minutes: 59));
      await repo.refreshKpDue();
      expect((await repo.getKpForecast()).payload, forecast(2.33));
      expect((await repo.refreshKpForecast(explicit: true)).payload, forecast(2.33));
      expect(kpRequests, 1);

      now = t0.add(const Duration(minutes: 60));
      await repo.refreshKpDue();
      expect(repo.usableKpForecast(), forecast(3.67));
      expect(kpRequests, 2);
      expect(requests(), 0);
    });

    test('keeps a good entry after failure and returns no payload from age six hours', () async {
      scriptKp(() async => okKp(2.33));
      await repo.getKpForecast();
      final WeatherCacheEntry? first = box.get(key);
      scriptKp(() async => const DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse));
      now = t0.add(const Duration(hours: 5, minutes: 59));
      final DataEnvelope<KpForecast> retained = await repo.refreshKpForecast();
      expect(repo.usableKpForecast(), forecast(2.33));
      expect(retained.payload, forecast(2.33));
      expect(retained.reason, FailureReason.malformedResponse);
      expect(retained.availability, Availability.available);

      now = t0.add(const Duration(hours: 6));
      expect(repo.usableKpForecast(), isNull);
      final DataEnvelope<KpForecast> expired = await repo.getKpForecast();
      expect(expired.payload, isNull);
      expect(expired.reason, FailureReason.malformedResponse);
      expect(box.get(key), same(first));
      expect(requests(), 0);
    });

    test('deduplicates independently and refreshDue only requests flux', () async {
      final Completer<DataEnvelope<KpForecast>> pending = Completer<DataEnvelope<KpForecast>>();
      scriptKp(() => pending.future);
      await repo.refreshDue();
      verifyNever(() => source.fetchKpForecast());
      expect(requests(), 1);

      final Future<DataEnvelope<KpForecast>> first = repo.refreshKpForecast();
      final Future<DataEnvelope<KpForecast>> second = repo.refreshKpForecast(explicit: true);
      expect(identical(first, second), isTrue);
      await repo.refreshDue();
      expect(requests(), 1);
      pending.complete(okKp(2.33));
      expect((await first).payload, forecast(2.33));
      expect((await second).payload, forecast(2.33));
      verify(() => source.fetchKpForecast()).called(1);
    });

    test('discards late Kp replies after reset', () async {
      final Completer<DataEnvelope<KpForecast>> pending = Completer<DataEnvelope<KpForecast>>();
      scriptKp(() => pending.future);
      final Future<DataEnvelope<KpForecast>> lateReply = repo.refreshKpForecast();
      await repo.reset();
      scriptKp(() async => okKp(3.67));
      await repo.refreshKpForecast();

      pending.complete(okKp(2.33));
      expect((await lateReply).payload, isNull);
      expect(repo.usableKpForecast(), forecast(3.67));
    });

    test('deletes a corrupt or foreign-schema Kp entry alone', () async {
      await repo.getSolarFlux();
      for (final String json in <String>['{', '{"schema":2}']) {
        await box.put(key, WeatherCacheEntry(
          h3Index: 'global', date: t0, fetchedAt: t0, cacheKey: key, jsonData: json,
        ));
        expect(repo.usableKpForecast(), isNull);
        await pumpEventQueue();
        expect(box.keys, <String>[CachedSpaceWeatherRepository.fluxKey]);
        expect(repo.usableSolarFlux(), a);
      }
    });

    test('passes transport Retry and persistence backoff through independently of flux', () async {
      repo.dispose();
      repo = build(flaky);
      scriptKp(() async => const DataEnvelope<KpForecast>.failed(FailureReason.timeout));
      expect((await repo.refreshKpForecast()).reason, FailureReason.timeout);
      scriptKp(() async => okKp(2.33));
      expect((await repo.refreshKpForecast()).reason, FailureReason.timeout);
      expect((await repo.refreshKpForecast(explicit: true)).payload, forecast(2.33));
      await repo.refreshDue();
      expect(repo.usableSolarFlux(), a);

      now = t0.add(const Duration(minutes: 60));
      flaky.failPuts = true;
      scriptKp(() async => okKp(3.67));
      expect((await repo.refreshKpForecast()).reason, FailureReason.persistenceFailure);
      expect(repo.usableKpForecast(), forecast(2.33));
      expect((await repo.refreshKpForecast(explicit: true)).reason, FailureReason.persistenceFailure);
      expect(repo.usableSolarFlux(), a);
      verify(() => source.fetchKpForecast()).called(3);
      expect(requests(), 1);
    });

    test('deletes a stored forecast whose values left the verified range', () async {
      scriptKp(() async => okKp(2.33));
      await repo.getKpForecast();
      final WeatherCacheEntry entry = box.get(key)!;
      final Map<String, dynamic> data = jsonDecode(entry.jsonData) as Map<String, dynamic>;
      ((data['bins'] as List<dynamic>).first as Map<String, dynamic>)['kp'] = 9.5;
      await box.put(key, WeatherCacheEntry(
        h3Index: entry.h3Index, date: entry.date, fetchedAt: entry.fetchedAt, cacheKey: key, jsonData: jsonEncode(data),
      ));
      expect(repo.usableKpForecast(), isNull);
      await pumpEventQueue();
      expect(box.keys, isEmpty);
    });

    test('never stores a forecast with too few bins and keeps the previous good one', () async {
      scriptKp(() async => okKp(2.33));
      await repo.getKpForecast();
      final KpForecast short = KpForecast(<KpBin>[
        for (int i = 0; i < 39; i++)
          KpBin(start: t0.add(Duration(hours: 3 * i)), kp: 5, status: KpStatus.predicted),
      ]);
      scriptKp(() async => DataEnvelope<KpForecast>(availability: Availability.available, payload: short));
      now = t0.add(const Duration(minutes: 60));
      final DataEnvelope<KpForecast> result = await repo.refreshKpForecast();
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.payload, forecast(2.33));
      expect(repo.usableKpForecast(), forecast(2.33));
    });

    test('keeps the backoff and failure count of each product apart', () async {
      scriptKp(() async => throw StateError('programming error in the source'));
      final DataEnvelope<KpForecast> failedKp = await repo.refreshKpForecast();
      expect(failedKp.reason, FailureReason.providerUnavailable);
      expect(failedKp.payload, isNull);
      // The Kp wait does not delay the first flux request.
      expect((await repo.refreshSolarFlux()).payload, a);

      now = t0.add(const Duration(hours: 24));
      stub(() async => failed(FailureReason.offline));
      expect((await repo.refreshSolarFlux()).reason, FailureReason.offline);
      // The flux wait does not delay a Kp request whose own wait is over.
      scriptKp(() async => okKp(2.33));
      expect((await repo.refreshKpForecast()).payload, forecast(2.33));
      verify(() => source.fetchKpForecast()).called(2);
    });
  });

  group('a good fetch', () {
    test('is stored once under the global key and getSolarFlux returns it as a usable envelope', () async {
      final DataEnvelope<SolarFlux30Day> result = await repo.getSolarFlux();
      expect(result.availability, Availability.available);
      expect(result.payload!.mean30, 100);
      expect(result.provenance!.provider, 'noaa-swpc');
      expect(result.provenance!.upstreamId, SolarFlux30Day.productId);
      expect(result.provenance!.fetchedAt, t0);
      expect(box.keys.toList(), <dynamic>['flux_30_day']);
      final WeatherCacheEntry entry = box.get('flux_30_day')!;
      expect(entry.h3Index, 'global');
      expect(entry.cacheKey, 'flux_30_day');
      expect(entry.date.toUtc(), DateTime.utc(2026, 12, 12));
      expect(entry.fetchedAt.toUtc(), t0);
      expect(repo.usableSolarFlux()!.mean30, 100);
    });

    test('a second getSolarFlux inside 24 hours makes no request', () async {
      await repo.getSolarFlux();
      now = t0.add(const Duration(hours: 23, minutes: 59));
      final DataEnvelope<SolarFlux30Day> again = await repo.getSolarFlux();
      await pumpEventQueue();
      expect(again.payload!.mean30, 100);
      expect(requests(), 1);
    });

    test('is read back by a new repository over the same box without a request', () async {
      await repo.getSolarFlux();
      repo.dispose();
      repo = build();
      expect(repo.usableSolarFlux()!.mean30, 100);
      await repo.refreshDue();
      expect(requests(), 1);
    });

    test('two concurrent refreshes call the source once and share the result', () async {
      final Completer<DataEnvelope<SolarFlux30Day>> pending = Completer<DataEnvelope<SolarFlux30Day>>();
      stub(() => pending.future);
      final Future<DataEnvelope<SolarFlux30Day>> first = repo.refreshSolarFlux();
      final Future<DataEnvelope<SolarFlux30Day>> second = repo.refreshSolarFlux();
      pending.complete(ok(a));
      final List<DataEnvelope<SolarFlux30Day>> results =
          await Future.wait(<Future<DataEnvelope<SolarFlux30Day>>>[first, second]);
      expect(requests(), 1);
      expect(results.first, results.last);
      expect(results.first.payload!.mean30, 100);
    });

    test('changes emits after a stored fetch and not after a failure', () async {
      int emitted = 0;
      final StreamSubscription<void> sub = repo.changes.listen((_) => emitted++);
      addTearDown(sub.cancel);
      await repo.refreshSolarFlux();
      await pumpEventQueue();
      expect(emitted, 1);
      now = t0.add(const Duration(hours: 25));
      answer(() => failed(FailureReason.providerUnavailable));
      await repo.refreshSolarFlux();
      await pumpEventQueue();
      expect(emitted, 1);
    });
  });

  group('the 24 hour refresh', () {
    test('a refresh 24 hours after the last success fetches, one minute earlier it does not', () async {
      await repo.refreshSolarFlux();
      answer(() => ok(b));
      now = t0.add(const Duration(hours: 24)).subtract(const Duration(minutes: 1));
      final DataEnvelope<SolarFlux30Day> early = await repo.refreshSolarFlux();
      expect(requests(), 1);
      expect(early.payload!.mean30, 100);
      now = t0.add(const Duration(hours: 24));
      final DataEnvelope<SolarFlux30Day> due = await repo.refreshSolarFlux();
      expect(requests(), 2);
      expect(due.payload!.mean30, 150);
      expect(due.provenance!.fetchedAt, now);
      expect(repo.usableSolarFlux()!.mean30, 150);
    });

    test('refreshDue fetches when nothing is cached and is free inside the interval', () async {
      await repo.refreshDue();
      expect(requests(), 1);
      await repo.refreshDue();
      expect(requests(), 1);
      now = t0.add(const Duration(hours: 24));
      await repo.refreshDue();
      expect(requests(), 2);
    });

    test('a due cached value is returned at once while the refresh runs in the background', () async {
      await repo.refreshSolarFlux();
      now = t0.add(const Duration(hours: 25));
      final Completer<DataEnvelope<SolarFlux30Day>> pending = Completer<DataEnvelope<SolarFlux30Day>>();
      stub(() => pending.future);
      final DataEnvelope<SolarFlux30Day> result = await repo.getSolarFlux();
      expect(result.payload!.mean30, 100);
      expect(result.availability, Availability.available);
      pending.complete(ok(b));
      await pumpEventQueue();
      expect(repo.usableSolarFlux()!.mean30, 150);
    });
  });

  group('the 30 day maximum age', () {
    test('a value 30 days minus a minute old is usable and 30 days old is not', () async {
      await repo.refreshSolarFlux();
      now = t0.add(const Duration(days: 30)).subtract(const Duration(minutes: 1));
      expect(repo.usableSolarFlux()!.mean30, 100);
      now = t0.add(const Duration(days: 30));
      expect(repo.usableSolarFlux(), isNull);
    });

    test('an unusable value is reported stale, kept, and not deleted until a replacement succeeds', () async {
      await repo.refreshSolarFlux();
      answer(() => failed(FailureReason.offline));
      now = t0.add(const Duration(days: 31));
      final DataEnvelope<SolarFlux30Day> result = await repo.getSolarFlux();
      await pumpEventQueue();
      expect(result.availability, Availability.stale);
      expect(result.payload!.mean30, 100);
      expect(repo.usableSolarFlux(), isNull);
      expect(box.containsKey('flux_30_day'), isTrue);
      answer(() => ok(c));
      now = now.add(const Duration(minutes: 1));
      await repo.refreshSolarFlux();
      expect(repo.usableSolarFlux()!.mean30, 80);
      expect(box.keys.toList(), <dynamic>['flux_30_day']);
    });

    test('a fetch time in the future cannot prove the value is current', () async {
      await repo.refreshSolarFlux();
      now = t0.subtract(const Duration(hours: 1));
      expect(repo.usableSolarFlux(), isNull);
    });
  });

  group('a failure never replaces the previous good value', () {
    final Map<FailureReason, bool> reasons = <FailureReason, bool>{
      FailureReason.malformedResponse: false,
      FailureReason.offline: true,
      FailureReason.timeout: true,
      FailureReason.rateLimited: false,
      FailureReason.providerUnavailable: false,
      FailureReason.unsupportedRequest: false,
    };
    // ignore: cascade_invocations
    reasons.forEach((FailureReason reason, bool transport) {
      test('$reason keeps the value, counts a failure and waits before the next request', () async {
        await repo.refreshSolarFlux();
        now = t0.add(const Duration(hours: 24));
        answer(() => failed(reason));
        final DataEnvelope<SolarFlux30Day> result = await repo.refreshSolarFlux();
        expect(result.payload!.mean30, 100);
        expect(result.reason, reason);
        expect(stored()['days'], hasLength(30));
        expect(repo.usableSolarFlux()!.mean30, 100);
        expect(requests(), 2);
        // Inside the wait: no request.
        now = now.add(const Duration(seconds: 2));
        final DataEnvelope<SolarFlux30Day> inside = await repo.refreshSolarFlux();
        expect(requests(), 2);
        expect(inside.payload!.mean30, 100);
        expect(inside.reason, reason);
        // After the wait (3 s for a transport failure, 2 min otherwise): a request.
        now = now.add(transport ? const Duration(seconds: 2) : const Duration(minutes: 2));
        await repo.refreshSolarFlux();
        expect(requests(), 3);
      });
    });

    test('a source that throws is a failed refresh, never a thrown error', () async {
      await repo.refreshSolarFlux();
      now = t0.add(const Duration(hours: 24));
      stub(() async => throw StateError('boom'));
      final DataEnvelope<SolarFlux30Day> result = await repo.refreshSolarFlux();
      expect(result.payload!.mean30, 100);
      expect(result.reason, FailureReason.providerUnavailable);
      await repo.refreshDue();
    });

    test('with nothing cached a failure is a failed envelope and nothing is written or invented', () async {
      answer(() => failed(FailureReason.offline));
      final DataEnvelope<SolarFlux30Day> result = await repo.refreshSolarFlux();
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.offline);
      expect(repo.usableSolarFlux(), isNull);
      expect(box.isEmpty, isTrue);
    });

    test('waits grow 2, 4, 8 minutes for provider failures and 3, 5, 8 seconds for transport ones', () async {
      answer(() => failed(FailureReason.providerUnavailable));
      for (final int minutes in <int>[2, 4, 8]) {
        await repo.refreshSolarFlux();
        final int before = requests();
        now = now.add(Duration(minutes: minutes, seconds: -1));
        await repo.refreshSolarFlux();
        expect(requests(), before, reason: 'inside the $minutes minute wait');
        now = now.add(const Duration(seconds: 1));
      }
      answer(() => failed(FailureReason.offline));
      repo.dispose();
      repo = build();
      for (final int seconds in <int>[3, 5, 8]) {
        await repo.refreshSolarFlux();
        final int before = requests();
        now = now.add(Duration(seconds: seconds - 1));
        await repo.refreshSolarFlux();
        expect(requests(), before, reason: 'inside the $seconds second wait');
        now = now.add(const Duration(seconds: 1));
      }
    });

    test('an explicit refresh skips a transport wait but never a provider-side backoff', () async {
      answer(() => failed(FailureReason.offline));
      await repo.refreshSolarFlux();
      await repo.refreshSolarFlux(explicit: true);
      expect(requests(), 2);
      answer(() => failed(FailureReason.rateLimited));
      now = now.add(const Duration(minutes: 1));
      await repo.refreshSolarFlux();
      final int before = requests();
      await repo.refreshSolarFlux(explicit: true);
      expect(requests(), before);
    });

    test('a payload outside the verified range is rejected, never written and never read as a flux', () async {
      final SolarFlux30Day wild = series(1000);
      answer(() => ok(wild));
      final DataEnvelope<SolarFlux30Day> result = await repo.refreshSolarFlux();
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.malformedResponse);
      expect(box.isEmpty, isTrue);
      expect(repo.usableSolarFlux(), isNull);
      // Previous good value survives a later rejected payload.
      answer(() => ok(a));
      now = now.add(const Duration(minutes: 5));
      await repo.refreshSolarFlux();
      answer(() => ok(wild));
      now = now.add(const Duration(hours: 24));
      final DataEnvelope<SolarFlux30Day> again = await repo.refreshSolarFlux();
      expect(again.payload!.mean30, 100);
      expect(again.reason, FailureReason.malformedResponse);
      expect(repo.usableSolarFlux()!.mean30, 100);
    });

    test('a write failure keeps the previous value, counts a failure and does not loop', () async {
      repo.dispose();
      repo = build(flaky);
      await repo.refreshSolarFlux();
      now = t0.add(const Duration(hours: 24));
      answer(() => ok(b));
      flaky.failPuts = true;
      int emitted = 0;
      final StreamSubscription<void> sub = repo.changes.listen((_) => emitted++);
      addTearDown(sub.cancel);
      final DataEnvelope<SolarFlux30Day> result = await repo.refreshSolarFlux();
      await pumpEventQueue();
      expect(result.payload!.mean30, 100);
      expect(result.reason, FailureReason.persistenceFailure);
      expect(repo.persistenceFailed, isTrue);
      expect(emitted, 0);
      expect(repo.usableSolarFlux()!.mean30, 100);
      expect(requests(), 2);
      await repo.refreshSolarFlux();
      expect(requests(), 2);
    });
  });

  group('late replies', () {
    test('a reply after dispose writes nothing and is expired', () async {
      final Completer<DataEnvelope<SolarFlux30Day>> pending = Completer<DataEnvelope<SolarFlux30Day>>();
      stub(() => pending.future);
      final Future<DataEnvelope<SolarFlux30Day>> request = repo.refreshSolarFlux();
      repo.dispose();
      pending.complete(ok(a));
      final DataEnvelope<SolarFlux30Day> result = await request;
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(box.isEmpty, isTrue);
    });

    test('a reply for a request superseded by a reset writes nothing and does not touch the new state', () async {
      final Completer<DataEnvelope<SolarFlux30Day>> pending = Completer<DataEnvelope<SolarFlux30Day>>();
      stub(() => pending.future);
      final Future<DataEnvelope<SolarFlux30Day>> request = repo.refreshSolarFlux();
      await repo.reset();
      pending.complete(ok(a));
      final DataEnvelope<SolarFlux30Day> result = await request;
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(box.isEmpty, isTrue);
      expect(repo.usableSolarFlux(), isNull);
    });

    test('a failure that arrives after a reset does not start a backoff for the new state', () async {
      final Completer<DataEnvelope<SolarFlux30Day>> pending = Completer<DataEnvelope<SolarFlux30Day>>();
      stub(() => pending.future);
      final Future<DataEnvelope<SolarFlux30Day>> request = repo.refreshSolarFlux();
      await repo.reset();
      pending.complete(failed(FailureReason.rateLimited));
      await request;
      answer(() => ok(a));
      await repo.refreshSolarFlux();
      expect(repo.usableSolarFlux()!.mean30, 100);
    });
  });

  group('stored entries', () {
    Future<void> seed() async {
      await repo.refreshSolarFlux();
      repo.dispose();
    }

    test('a corrupt entry is deleted alone and read as absent', () async {
      await seed();
      await box.put(
        'unrelated',
        WeatherCacheEntry(h3Index: 'x', date: t0, jsonData: '{}', fetchedAt: t0, cacheKey: 'unrelated'),
      );
      await box.put(
        CachedSpaceWeatherRepository.fluxKey,
        WeatherCacheEntry(h3Index: 'global', date: t0, jsonData: '{not json', fetchedAt: t0, cacheKey: 'flux_30_day'),
      );
      repo = build();
      expect(repo.usableSolarFlux(), isNull);
      await pumpEventQueue();
      expect(box.containsKey('flux_30_day'), isFalse);
      expect(box.containsKey('unrelated'), isTrue);
    });

    test('an entry with another schema number is deleted alone and read as absent', () async {
      await seed();
      await box.put(
        'unrelated',
        WeatherCacheEntry(h3Index: 'x', date: t0, jsonData: '{}', fetchedAt: t0, cacheKey: 'unrelated'),
      );
      await rewrite((Map<String, dynamic> m) => m['schema'] = 2);
      repo = build();
      expect(repo.usableSolarFlux(), isNull);
      final DataEnvelope<SolarFlux30Day> result = await repo.getSolarFlux();
      expect(result.payload?.mean30, 100, reason: 'a replacement fetch lands in the same call');
      await pumpEventQueue();
      expect(box.containsKey('unrelated'), isTrue);
      expect(stored()['schema'], 1);
    });

    test('an entry whose values left the verified range is deleted and never used', () async {
      await seed();
      await rewrite((Map<String, dynamic> m) => ((m['days'] as List<dynamic>).first as Map<String, dynamic>)['sfu'] = 9999);
      repo = build();
      expect(repo.usableSolarFlux(), isNull);
      await pumpEventQueue();
      expect(box.containsKey('flux_30_day'), isFalse);
    });

    test('an entry with too few days is deleted and never used', () async {
      await seed();
      await rewrite((Map<String, dynamic> m) => m['days'] = (m['days'] as List<dynamic>).take(5).toList());
      repo = build();
      expect(repo.usableSolarFlux(), isNull);
      await pumpEventQueue();
      expect(box.containsKey('flux_30_day'), isFalse);
    });

    test('an unreadable box reads as nothing retained', () async {
      await seed();
      await box.close();
      repo = build();
      expect(repo.usableSolarFlux(), isNull);
      box = await Hive.openBox<WeatherCacheEntry>('spaceWeatherCache');
    });
  });
}
