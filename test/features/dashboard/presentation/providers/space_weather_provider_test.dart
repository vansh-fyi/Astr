// The solar flux input providers (NSKY-03, D-22, D-25): live, estimated or reference provenance,
// never missing and never zero, a verdict that never waits on them, and a cache revision that
// rebuilds the input quietly. The cache is a real CachedSpaceWeatherRepository over a temp Hive box
// and a mock source; the weather providers are made to throw if anything reads them. Nothing here
// touches a network, and the asset bundle is replaced by an in-memory handler.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/datasources/noaa_space_weather_service.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_space_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/solar_cycle_table.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_space_weather_source.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';

class SourceMock extends Mock implements ISpaceWeatherSource {}

/// A datasource double that counts requests and returns the parsed-response shape without a Dio call.
class ScriptedService extends NoaaSpaceWeatherService {
  ScriptedService(this.sfu) : super(Dio());
  final double sfu;
  int requests = 0;

  @override
  Future<Map<String, dynamic>> getSolarFlux30Day() async {
    requests++;
    return <String, dynamic>{
      'time': <String>[
        for (int i = 0; i < 30; i++) DateTime.utc(2026, 12, 11, 20).subtract(Duration(days: 29 - i)).toIso8601String(),
      ],
      'flux': List<double>.filled(30, sfu),
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const String assetKey = 'assets/data/solar_cycle_predicted.json';
  final DateTime t0 = DateTime.utc(2026, 12, 12, 6);
  late DateTime now;
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late SourceMock source;
  late CachedSpaceWeatherRepository repo;

  SolarFlux30Day series(double sfu) => SolarFlux30Day(<SolarFluxDay>[
        for (int i = 0; i < 30; i++)
          SolarFluxDay(time: DateTime.utc(2026, 12, 11, 20).subtract(Duration(days: 29 - i)), sfu: sfu),
      ]);
  DataEnvelope<SolarFlux30Day> ok(double sfu) => DataEnvelope<SolarFlux30Day>(
        availability: Availability.available,
        payload: series(sfu),
        provenance: const Provenance(provider: 'noaa-swpc', schemaVersion: 1),
      );
  void answer(DataEnvelope<SolarFlux30Day> Function() build) =>
      when(() => source.fetchSolarFlux30Day()).thenAnswer((_) async => build());

  /// A table with one row for December 2026 and one for January 2027.
  SolarCycleTable table() => SolarCycleTable.parse(jsonEncode(<String, dynamic>{
        'issued': '2026-12-12',
        'sourceUrl': 'https://example.invalid/predicted',
        'sourceSha256': 'abc',
        'months': <Map<String, dynamic>>[
          <String, dynamic>{'month': '2026-12', 'f107': 121.0},
          <String, dynamic>{'month': '2027-01', 'f107': 119.5},
        ],
      }));

  ProviderContainer containerFor({SolarCycleTable? withTable, bool tableFails = false}) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      observerClockProvider.overrideWithValue(() => now),
      spaceWeatherRepositoryProvider.overrideWithValue(repo),
      solarCycleTableProvider.overrideWith((Ref ref) => tableFails ? null : withTable),
      // Anything that reads weather or the observer context is a bug in this file.
      weatherRepositoryProvider.overrideWith((Ref ref) => throw StateError('weather was read')),
      astrContextProvider.overrideWith(() => throw StateError('the observer context was read')),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<SolarFluxInput> settle(ProviderContainer c) async {
    c.listen(solarFluxInputProvider, (_, __) {});
    return c.read(solarFluxInputProvider.future);
  }

  /// Waits for the provider to hold a value matching [test], following revisions.
  Future<SolarFluxInput> until(ProviderContainer c, bool Function(SolarFluxInput) test) async {
    for (int i = 0; i < 60; i++) {
      final SolarFluxInput? value = c.read(solarFluxInputProvider).valueOrNull;
      if (value != null && test(value)) return value;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return c.read(solarFluxInputProvider).requireValue;
  }

  setUp(() async {
    now = t0;
    directory = await Directory.systemTemp.createTemp('astr-sw-provider-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('spaceWeatherCache');
    source = SourceMock();
    answer(() => const DataEnvelope<SolarFlux30Day>.failed(FailureReason.offline));
    repo = CachedSpaceWeatherRepository(inner: source, cacheBox: box, now: () => now);
  });
  tearDown(() async {
    repo.dispose();
    if (box.isOpen) await box.close();
    await directory.delete(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null);
    rootBundle.evict(assetKey);
  });

  group('solarFluxInputProvider', () {
    test('a usable cached flux is live and is the cache 30 day mean', () async {
      answer(() => ok(118));
      await repo.refreshSolarFlux();
      final SolarFluxInput input = await settle(containerFor(withTable: table()));
      expect(input.provenance, SolarFluxProvenance.live);
      expect(input.f30, 118);
    });

    test('with no cache and a loaded table it is estimated at the table value for the current month', () async {
      final SolarFluxInput input = await settle(containerFor(withTable: table()));
      expect(input.provenance, SolarFluxProvenance.estimated);
      expect(input.f30, 121);
    });

    test('the table month follows the observer clock', () async {
      now = DateTime.utc(2027, 1, 20, 3);
      final SolarFluxInput input = await settle(containerFor(withTable: table()));
      expect(input.provenance, SolarFluxProvenance.estimated);
      expect(input.f30, 119.5);
    });

    test('a table with no row for the month gives the reference, never a missing value', () async {
      now = DateTime.utc(2031, 5, 1);
      final SolarFluxInput input = await settle(containerFor(withTable: table()));
      expect(input, SolarFluxInput.reference);
      expect(input.f30, isPositive);
    });

    test('a table that failed to load gives the reference, never an error and never zero', () async {
      final SolarFluxInput input = await settle(containerFor(tableFails: true));
      expect(input, SolarFluxInput.reference);
      expect(input.f30, isNonZero);
    });

    test('a cached flux older than the maximum age is not live: the table is used', () async {
      answer(() => ok(118));
      await repo.refreshSolarFlux();
      now = t0.add(CachedSpaceWeatherRepository.fluxMaxAge);
      final SolarFluxInput input = await settle(containerFor(withTable: table()));
      expect(input.provenance, SolarFluxProvenance.estimated);
    });

    test('a failing fetch leaves the previous input unchanged', () async {
      answer(() => ok(118));
      await repo.refreshSolarFlux();
      final ProviderContainer container = containerFor(withTable: table());
      final SolarFluxInput before = await settle(container);
      now = t0.add(const Duration(hours: 25));
      answer(() => const DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse));
      await repo.refreshSolarFlux();
      await pumpEventQueue();
      expect(await settle(container), before);
      expect(before.provenance, SolarFluxProvenance.live);
    });

    test('a landed fetch rebuilds the input quietly, from estimated to live', () async {
      final ProviderContainer container = containerFor(withTable: table());
      expect((await settle(container)).provenance, SolarFluxProvenance.estimated);
      answer(() => ok(131));
      await repo.refreshSolarFlux();
      final SolarFluxInput landed = await until(container, (SolarFluxInput i) => i.provenance == SolarFluxProvenance.live);
      expect(landed.f30, 131);
    });

    test('a request that never answers does not hold the input: it resolves at once from the table', () async {
      final Completer<DataEnvelope<SolarFlux30Day>> never = Completer<DataEnvelope<SolarFlux30Day>>();
      when(() => source.fetchSolarFlux30Day()).thenAnswer((_) => never.future);
      unawaited(repo.refreshSolarFlux());
      final SolarFluxInput input =
          await settle(containerFor(withTable: table())).timeout(const Duration(seconds: 2));
      expect(input.provenance, SolarFluxProvenance.estimated);
    });

    test('it never reads weather or the observer context (the overrides throw if it does)', () async {
      final ProviderContainer container = containerFor(withTable: table());
      expect((await settle(container)).f30, isPositive);
      expect(container.read(solarFluxInputProvider).hasError, isFalse);
    });
  });

  group('spaceWeatherRepositoryProvider', () {
    test('creating it triggers one refresh of the due flux and does not block', () async {
      final ScriptedService service = ScriptedService(117);
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        observerClockProvider.overrideWithValue(() => now),
        spaceWeatherServiceProvider.overrideWithValue(service),
      ]);
      addTearDown(container.dispose);
      final CachedSpaceWeatherRepository created = container.read(spaceWeatherRepositoryProvider);
      expect(created.usableSolarFlux(), isNull, reason: 'the first read does not wait for the network');
      await pumpEventQueue();
      expect(service.requests, 1);
      expect(created.usableSolarFlux()!.mean30, 117);
      // A second read of the same provider is the same repository and makes no second request.
      expect(container.read(spaceWeatherRepositoryProvider), same(created));
      await pumpEventQueue();
      expect(service.requests, 1);
    });

    test('the revision provider emits when the cache changes', () async {
      final ProviderContainer container = containerFor();
      final List<int> seen = <int>[];
      container.listen<AsyncValue<void>>(spaceWeatherRevisionProvider, (_, __) => seen.add(1));
      answer(() => ok(125));
      await repo.refreshSolarFlux();
      await pumpEventQueue();
      expect(seen, isNotEmpty);
    });
  });

  group('solarCycleTableProvider', () {
    void mockAsset(Future<ByteData?> Function() reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (ByteData? message) => reply());
    }

    ByteData bytes(String text) => ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));

    test('reads and parses the bundled asset', () async {
      rootBundle.evict(assetKey);
      mockAsset(() async => bytes(jsonEncode(<String, dynamic>{
            'issued': '2026-12-12',
            'sourceUrl': 'u',
            'sourceSha256': 's',
            'months': <Map<String, dynamic>>[
              <String, dynamic>{'month': '2026-12', 'f107': 121.0},
            ],
          })));
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final SolarCycleTable? loaded = await container.read(solarCycleTableProvider.future);
      expect(loaded!.fluxForMonth(DateTime.utc(2026, 12, 3)), 121);
    });

    test('an unparseable asset is null, never an error', () async {
      rootBundle.evict(assetKey);
      mockAsset(() async => bytes('{not json'));
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(await container.read(solarCycleTableProvider.future), isNull);
    });

    test('a table whose values are out of range is null, never an error', () async {
      rootBundle.evict(assetKey);
      mockAsset(() async => bytes(jsonEncode(<String, dynamic>{
            'issued': 'i',
            'sourceUrl': 'u',
            'sourceSha256': 's',
            'months': <Map<String, dynamic>>[
              <String, dynamic>{'month': '2026-12', 'f107': 9999},
            ],
          })));
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(await container.read(solarCycleTableProvider.future), isNull);
    });

    test('a missing asset is null, never an error', () async {
      rootBundle.evict(assetKey);
      mockAsset(() async => null);
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(await container.read(solarCycleTableProvider.future), isNull);
    });
  });
}
