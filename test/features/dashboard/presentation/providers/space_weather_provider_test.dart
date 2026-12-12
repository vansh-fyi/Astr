// The solar flux input providers (NSKY-03, D-22, D-25): live, estimated or reference provenance,
// never missing and never zero, a verdict that never waits on them, and a cache revision that
// rebuilds the input quietly. The cache is a real CachedSpaceWeatherRepository over a temp Hive box
// and a mock source; the weather providers are made to throw if anything reads them. Nothing here
// touches a network, and the asset bundle is replaced by an in-memory handler.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/datasources/noaa_space_weather_service.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_space_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/solar_cycle_table.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/domain/repositories/i_space_weather_source.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../widgets/conditions_card_test.dart' show FixedObserver;

class SourceMock extends Mock implements ISpaceWeatherSource {}

class _NoLightService extends Mock implements ILightPollutionService {}

/// A measured zone of `zone` for one place only.
class _ZoneAt extends VisibilityNotifier {
  _ZoneAt(GeoLocation place, int zone) : super(_NoLightService()) {
    state = VisibilityState(
        lightPollution: LightPollution(
            visibilityIndex: zone,
            artificialRatio: 1,
            radiance: 1,
            mpsas: 21.3,
            source: LightPollutionSource.precise,
            zone: '$zone'),
        availability: Availability.available,
        location: place);
  }
}

/// The viewing conditions a test sets by hand, standing in for the Sun, cloud, Moon and zone inputs.
final StateProvider<AuroraViewing> _viewingSource = StateProvider<AuroraViewing>((Ref ref) => AuroraViewing.none);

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
  setUpAll(tz_data.initializeTimeZones);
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

    testWidgets('mounted flux expires exactly at the cache limit while NOAA is offline', (WidgetTester tester) async {
      answer(() => ok(118));
      await tester.runAsync(() => repo.refreshSolarFlux());
      answer(() => const DataEnvelope<SolarFlux30Day>.failed(FailureReason.offline));
      now = t0.add(CachedSpaceWeatherRepository.fluxMaxAge).subtract(const Duration(seconds: 1));
      await tester.runAsync(() => repo.refreshSolarFlux());

      final ProviderContainer container = containerFor(withTable: table());
      container.listen(solarFluxInputProvider, (_, __) {});
      expect(container.read(solarFluxInputProvider).requireValue.provenance, SolarFluxProvenance.live);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(solarFluxInputProvider).requireValue,
          const SolarFluxInput(f30: 119.5, provenance: SolarFluxProvenance.estimated));
      container.dispose();
    });

    testWidgets('mounted fallback takes the new month at UTC midnight', (WidgetTester tester) async {
      now = DateTime.utc(2026, 12, 31, 23, 59, 59);
      final ProviderContainer container = containerFor(withTable: table());
      container.listen(solarFluxInputProvider, (_, __) {});
      expect(container.read(solarFluxInputProvider).requireValue.f30, 121);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(solarFluxInputProvider).requireValue.f30, 119.5);
      container.dispose();
    });

    test('a table with no row for the month gives the reference, never a missing value', () async {
      now = DateTime.utc(2031, 5);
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
    test('an unopened optional box uses the bundled flux and unavailable Kp without a fetch', () async {
      await box.close();
      final ScriptedService service = ScriptedService(117);
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        observerClockProvider.overrideWithValue(() => now),
        spaceWeatherServiceProvider.overrideWithValue(service),
        solarCycleTableProvider.overrideWith((Ref ref) => table()),
      ]);
      addTearDown(container.dispose);
      final CachedSpaceWeatherRepository created = container.read(spaceWeatherRepositoryProvider);
      expect(created.persistenceFailed, isTrue);
      expect(await settle(container),
          const SolarFluxInput(f30: 121, provenance: SolarFluxProvenance.estimated));
      final DataEnvelope<KpForecast> kp = await created.getKpForecast();
      expect(kp.payload, isNull);
      expect(kp.reason, FailureReason.persistenceFailure);
      expect(service.requests, 0);
    });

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

  group('aurora input (AUR-01, AUR-02, D-33, D-40)', () {
    const GeoLocation tromso = GeoLocation(latitude: 69.65, longitude: 18.96);
    const GeoLocation reykjavik = GeoLocation(latitude: 64.15, longitude: -21.9);
    const GeoLocation mumbai = GeoLocation(latitude: 19.08, longitude: 72.88);
    const GeoLocation denpasar = GeoLocation(latitude: -8.65, longitude: 115.22);
    // The forecast covers 12 Dec 00:00 UTC for 40 bins (5 days); the selected hour is 12 Dec 20:00 UTC, bin 18:00.
    final DateTime coverage = DateTime.utc(2026, 12, 12);
    final DateTime selected = DateTime.utc(2026, 12, 12, 20);
    late FixedObserver observer;

    KpForecast kpForecast({double Function(int)? kp, int bins = 40}) => KpForecast(<KpBin>[
          for (int i = 0; i < bins; i++)
            KpBin(
                start: coverage.add(Duration(hours: 3 * i)),
                kp: kp?.call(i) ?? 2.0,
                status: i < 2 ? KpStatus.observed : (i == 2 ? KpStatus.estimated : KpStatus.predicted)),
        ]);
    DataEnvelope<KpForecast> okKp({double Function(int)? kp}) =>
        DataEnvelope<KpForecast>(availability: Availability.available, payload: kpForecast(kp: kp));
    // Every Kp fetch the source sees is counted here (mocktail's verify forgets calls it has already checked).
    int kpCalls = 0;
    void scriptKp(Future<DataEnvelope<KpForecast>> Function() build) => when(() => source.fetchKpForecast()).thenAnswer((_) {
          kpCalls++;
          return build();
        });
    void kpOk({double Function(int)? kp}) => scriptKp(() async => okKp(kp: kp));
    void kpFails(FailureReason reason) => scriptKp(() async => DataEnvelope<KpForecast>.failed(reason));
    int kpRequests() => kpCalls;

    ProviderContainer containerAt(GeoLocation place,
        {DateTime? date, List<Override> extra = const <Override>[], bool handViewing = true}) {
      observer = FixedObserver(place, date: date ?? selected);
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        observerClockProvider.overrideWithValue(() => now),
        astrContextProvider.overrideWith(() => observer),
        spaceWeatherRepositoryProvider.overrideWithValue(repo),
        // The viewing conditions are set by hand unless a test derives them from the real sources.
        if (handViewing) auroraViewingProvider.overrideWith((Ref ref) => ref.watch(_viewingSource)),
        ...extra,
      ]);
      addTearDown(container.dispose);
      return container;
    }

    /// Reads the state until the result has settled (a first fetch bumps the cache revision, which reloads once more).
    Future<CurrentInput<AuroraReading>> settled(ProviderContainer c) async {
      await c.read(astrContextProvider.future);
      c.listen(auroraInputStateProvider, (_, __) {});
      for (int i = 0; i < 60; i++) {
        await c.read(auroraInputResultProvider.future);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (!c.read(auroraInputStateProvider).isLoading) break;
      }
      return c.read(auroraInputStateProvider);
    }

    setUp(() {
      now = t0;
      kpCalls = 0;
    });

    group('eligibility comes first (D-40)', () {
      for (final (String, GeoLocation) p in <(String, GeoLocation)>[('Mumbai', mumbai), ('Denpasar', denpasar)]) {
        test('${p.$1}: no key, pending with no key, and nothing else is read or called', () async {
          kpOk();
          final ProviderContainer c = containerAt(p.$2, extra: <Override>[
            // Anything the aurora path reads for an ineligible place is a bug: each of these throws.
            spaceWeatherRepositoryProvider.overrideWith((Ref ref) => throw StateError('the repository was read')),
            weatherInputStateProvider.overrideWith((Ref ref) => throw StateError('weather was read')),
            moonPhaseStateProvider.overrideWith((Ref ref) => throw StateError('the Moon phase was read')),
            auroraAltitudesResultProvider.overrideWith((Ref ref) => throw StateError('the Sun and Moon were read')),
            visibilityProvider.overrideWith((Ref ref) => throw StateError('the zone was read')),
            auroraViewingProvider.overrideWith((Ref ref) => throw StateError('the viewing was read')),
          ]);
          await c.read(astrContextProvider.future);
          expect(c.read(auroraEligibleProvider), isFalse);
          expect(c.read(auroraInputKeyProvider), isNull);
          final CurrentInput<AuroraReading> result = await c.read(auroraInputResultProvider.future);
          expect(result.isLoading, isTrue);
          expect(result.key, isNull);
          final CurrentInput<AuroraReading> state = c.read(auroraInputStateProvider);
          expect(state.isLoading, isTrue);
          expect(state.key, isNull);
          expect(state.value, isNull);
          expect(state.hasError, isFalse);
          await retryAuroraIn(c);
          await pumpEventQueue();
          verifyNever(() => source.fetchKpForecast());
        });
      }

      test('Tromso: the key names the model and the UTC hour, and exactly one Kp fetch is made', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        final CurrentInput<AuroraReading> state = await settled(c);
        final ObserverInputKey key = c.read(auroraInputKeyProvider)!;
        expect(key.model, 'aurora-chance-1');
        expect(key.instant, DateTime.utc(2026, 12, 12, 20));
        expect(key.latitude, tromso.latitude);
        expect(state.key, key);
        expect(state.hasValue, isTrue);
        expect(kpRequests(), 1);
      });

      test('a minute tick keeps the key, a new hour or place changes it', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso, date: DateTime.utc(2026, 12, 12, 20, 5));
        await c.read(astrContextProvider.future);
        final ObserverInputKey first = c.read(auroraInputKeyProvider)!;
        observer.selectDate(DateTime.utc(2026, 12, 12, 20, 47));
        expect(c.read(auroraInputKeyProvider), first);
        observer.selectDate(DateTime.utc(2026, 12, 12, 21, 1));
        expect(c.read(auroraInputKeyProvider), isNot(first));
      });
    });

    group('the reading', () {
      test('the bin containing the hour gives the level, the kp in thirds and the status', () async {
        kpOk(kp: (int i) => i == 6 ? 4.67 : 0.33);
        final CurrentInput<AuroraReading> state = await settled(containerAt(tromso));
        final AuroraReading r = state.value!;
        expect(r.binStart, DateTime.utc(2026, 12, 12, 18));
        expect(r.kp, 4.67);
        expect(r.status, KpStatus.predicted);
        expect(r.level, AstrAuroraModel.assess(4.67, tromso.latitude, tromso.longitude)!.level);
        expect(r.level, AuroraLevel.likely);
        expect(r.blocker, AuroraBlocker.none);
        expect(r.fetchedAt, t0);
      });

      test('a neighbouring bin is never borrowed', () async {
        // Only the 18:00 bin is loud; the 15:00 and 21:00 bins are quiet and must not leak in.
        kpOk(kp: (int i) => i == 6 ? 0.0 : 8.0);
        final AuroraReading r = (await settled(containerAt(tromso))).value!;
        expect(r.kp, 0.0);
        expect(r.binStart, DateTime.utc(2026, 12, 12, 18));
      });

      test('the bin is picked across a UTC day boundary', () async {
        kpOk(kp: (int i) => i.toDouble() / 10);
        final AuroraReading r =
            (await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 13, 1, 30)))).value!;
        expect(r.binStart, DateTime.utc(2026, 12, 13));
        expect(r.kp, 8 / 10);
      });
    });

    group('KpForecast.binFor agrees with AstrAuroraModel.kpBinStartEpoch', () {
      final KpForecast forecast = kpForecast();
      int epoch(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
      for (final DateTime at in <DateTime>[
        DateTime.utc(2026, 12, 12),
        DateTime.utc(2026, 12, 12, 2, 59, 59, 999),
        DateTime.utc(2026, 12, 12, 3),
        DateTime.utc(2026, 12, 12, 20),
        DateTime.utc(2026, 12, 12, 23, 59, 59),
        DateTime.utc(2026, 12, 13),
        DateTime.utc(2026, 12, 13, 0, 0, 1),
        DateTime.utc(2026, 12, 16, 23, 59, 59),
      ]) {
        test('${at.toIso8601String()}: the bin start is the model bin start', () {
          final KpBin bin = forecast.binFor(at)!;
          expect(epoch(bin.start), AstrAuroraModel.kpBinStartEpoch(at.millisecondsSinceEpoch / 1000));
        });
      }

      test('outside the covered span there is no bin at all', () {
        expect(forecast.binFor(DateTime.utc(2026, 12, 11, 23, 59, 59)), isNull);
        expect(forecast.binFor(DateTime.utc(2026, 12, 17)), isNull);
      });
    });

    group('unusable space weather is a disclosed failure, never a reading (D-33)', () {
      void expectUnavailable(CurrentInput<AuroraReading> state, {bool retryable = true}) {
        expect(state.isLoading, isFalse);
        expect(state.value, isNull, reason: 'no last-known value and no zero');
        expect(state.error, isA<AuroraUnavailableFailure>());
        final AuroraUnavailableFailure failure = state.error! as AuroraUnavailableFailure;
        expect(failure.unsupported, isFalse);
        expect(failure.retryable, retryable);
        expect(auroraCanRetry(state), retryable);
      }

      test('an absent forecast', () async {
        kpFails(FailureReason.providerUnavailable);
        expectUnavailable(await settled(containerAt(tromso)));
      });

      test('a rejected response', () async {
        kpFails(FailureReason.malformedResponse);
        expectUnavailable(await settled(containerAt(tromso)));
      });

      test('a transport failure', () async {
        kpFails(FailureReason.offline);
        expectUnavailable(await settled(containerAt(tromso)));
      });

      test('a source that throws', () async {
        scriptKp(() => throw StateError('boom'));
        expectUnavailable(await settled(containerAt(tromso)));
      });

      test('a forecast older than 6 hours, even when the refresh fails, is no reading', () async {
        kpOk();
        await repo.refreshKpForecast();
        now = t0.add(CachedSpaceWeatherRepository.kpMaxAge);
        kpFails(FailureReason.offline);
        expectUnavailable(await settled(containerAt(tromso)));
      });

      test('a forecast just under 6 hours old whose refresh fails is still the reading', () async {
        kpOk();
        await repo.refreshKpForecast();
        now = t0.add(const Duration(hours: 5, minutes: 59));
        kpFails(FailureReason.offline);
        final CurrentInput<AuroraReading> state = await settled(containerAt(tromso));
        expect(state.hasValue, isTrue);
        expect(state.value!.fetchedAt, t0);
      });

      for (final bool replacementIsPending in <bool>[false, true]) {
        testWidgets('a fixed hour drops Kp at expiry, with replacement pending: $replacementIsPending',
            (WidgetTester tester) async {
          kpOk();
          await tester.runAsync(() => repo.refreshKpForecast());
          final Completer<DataEnvelope<KpForecast>> refresh = Completer<DataEnvelope<KpForecast>>();
          if (replacementIsPending) {
            scriptKp(() => refresh.future);
          } else {
            kpFails(FailureReason.offline);
          }
          now = t0.add(CachedSpaceWeatherRepository.kpMaxAge).subtract(const Duration(seconds: 1));
          final ProviderContainer container = containerAt(tromso);
          await container.read(astrContextProvider.future);
          container.listen(auroraInputStateProvider, (_, __) {});
          await container.read(auroraInputResultProvider.future);
          expect(container.read(auroraInputStateProvider).hasValue, isTrue);
          final ObserverInputKey? key = container.read(auroraInputKeyProvider);

          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(container.read(auroraInputKeyProvider), key);
          expectUnavailable(container.read(auroraInputStateProvider));
          if (replacementIsPending) {
            expect(container.read(auroraInputResultProvider).isLoading, isTrue);
            refresh.complete(const DataEnvelope<KpForecast>.failed(FailureReason.offline));
            await container.read(auroraInputResultProvider.future);
            await tester.pump(const Duration(milliseconds: 1));
            expectUnavailable(container.read(auroraInputStateProvider));
          }
          container.dispose();
          await tester.pump(const Duration(milliseconds: 1));
        });
      }

      test('an hour past the coverage is unsupported and Retry is not offered', () async {
        kpOk();
        final CurrentInput<AuroraReading> state =
            await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 17, 0, 30)));
        expect(state.value, isNull);
        final AuroraUnavailableFailure failure = state.error! as AuroraUnavailableFailure;
        expect(failure.unsupported, isTrue);
        expect(failure.retryable, isFalse);
        expect(failure.beyondCoverage, isTrue);
        expect(auroraCanRetry(state), isFalse);
      });

      test('the last covered hour is still a reading and the first uncovered one is not', () async {
        kpOk();
        expect((await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 16, 23, 59)))).hasValue, isTrue);
        final CurrentInput<AuroraReading> past = await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 17)));
        expect(past.hasValue, isFalse);
        expect((past.error! as AuroraUnavailableFailure).unsupported, isTrue);
      });

      test('an hour before the coverage is unsupported but not "ahead"', () async {
        kpOk();
        final CurrentInput<AuroraReading> state =
            await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 11, 12)));
        final AuroraUnavailableFailure failure = state.error! as AuroraUnavailableFailure;
        expect(failure.unsupported, isTrue);
        expect(failure.beyondCoverage, isFalse);
        expect(auroraCanRetry(state), isFalse);
      });
    });

    group('AuroraEligibility.evaluate', () {
      final KpForecast forecast = kpForecast(kp: (int i) => 4.67);
      (AuroraReading?, AuroraUnavailableFailure?) decide({AuroraViewing viewing = AuroraViewing.none, DateTime? at}) =>
          AuroraEligibility.evaluate(forecast: forecast, instant: at ?? selected, place: tromso, viewing: viewing);

      test('exactly one of the reading and the failure is set', () {
        final (AuroraReading?, AuroraUnavailableFailure?) ok = decide();
        expect(ok.$1, isNotNull);
        expect(ok.$2, isNull);
        final (AuroraReading?, AuroraUnavailableFailure?) none = AuroraEligibility.evaluate(
            forecast: null, instant: selected, place: tromso);
        expect(none.$1, isNull);
        expect(none.$2, isNotNull);
        expect(none.$2!.retryable, isTrue);
      });

      test('a place that is not eligible gives no reading', () {
        final (AuroraReading?, AuroraUnavailableFailure?) r =
            AuroraEligibility.evaluate(forecast: forecast, instant: selected, place: mumbai);
        expect(r.$1, isNull);
      });

      test('cloud above 70 percent gives cloud and Sun altitude above -12 gives daylight, daylight first', () {
        expect(decide(viewing: const AuroraViewing(cloudFraction: 0.8)).$1!.blocker, AuroraBlocker.cloud);
        expect(decide(viewing: const AuroraViewing(sunAltitudeDeg: -5)).$1!.blocker, AuroraBlocker.daylight);
        expect(decide(viewing: const AuroraViewing(sunAltitudeDeg: -5, cloudFraction: 0.8)).$1!.blocker,
            AuroraBlocker.daylight);
      });

      test('the Moon note needs the Moon above the horizon and at least half lit', () {
        const AuroraViewing base = AuroraViewing(sunAltitudeDeg: -30, cloudFraction: 0.1);
        AuroraBlocker moon(double altitude, double lit) => decide(
            viewing: AuroraViewing(
                sunAltitudeDeg: base.sunAltitudeDeg,
                cloudFraction: base.cloudFraction,
                moonAltitudeDeg: altitude,
                moonIlluminatedFraction: lit)).$1!.blocker;
        expect(moon(20, 0.8), AuroraBlocker.moon);
        expect(moon(0.01, 0.5), AuroraBlocker.moon);
        expect(moon(0, 0.5), AuroraBlocker.none, reason: 'altitude 0.0 is not above the horizon');
        expect(moon(20, 0.49), AuroraBlocker.none);
        expect(moon(-10, 1), AuroraBlocker.none);
      });

      test('the zone note starts at zone 7', () {
        expect(decide(viewing: const AuroraViewing(zone: 6)).$1!.blocker, AuroraBlocker.none);
        expect(decide(viewing: const AuroraViewing(zone: 7)).$1!.blocker, AuroraBlocker.zone);
        expect(decide(viewing: const AuroraViewing(zone: 9)).$1!.blocker, AuroraBlocker.zone);
      });

      test('the order is daylight, cloud, Moon, zone, first match wins', () {
        const AuroraViewing all = AuroraViewing(
            sunAltitudeDeg: -5, cloudFraction: 0.9, moonAltitudeDeg: 20, moonIlluminatedFraction: 0.8, zone: 8);
        expect(decide(viewing: all).$1!.blocker, AuroraBlocker.daylight);
        expect(
            decide(
                viewing: const AuroraViewing(
                    sunAltitudeDeg: -30, cloudFraction: 0.9, moonAltitudeDeg: 20, moonIlluminatedFraction: 0.8, zone: 8)).$1!.blocker,
            AuroraBlocker.cloud);
        expect(
            decide(
                viewing: const AuroraViewing(
                    sunAltitudeDeg: -30, cloudFraction: 0.2, moonAltitudeDeg: 20, moonIlluminatedFraction: 0.8, zone: 8)).$1!.blocker,
            AuroraBlocker.moon);
        expect(
            decide(
                viewing: const AuroraViewing(
                    sunAltitudeDeg: -30, cloudFraction: 0.2, moonAltitudeDeg: -3, moonIlluminatedFraction: 0.8, zone: 8)).$1!.blocker,
            AuroraBlocker.zone);
      });

      test('a missing input claims nothing', () {
        expect(decide().$1!.blocker, AuroraBlocker.none);
        expect(decide(viewing: const AuroraViewing(moonAltitudeDeg: 20)).$1!.blocker, AuroraBlocker.none,
            reason: 'a Moon altitude without its lit fraction is no Moon note');
        expect(decide(viewing: const AuroraViewing(moonIlluminatedFraction: 0.9)).$1!.blocker, AuroraBlocker.none);
        expect(decide(viewing: const AuroraViewing(sunAltitudeDeg: double.nan, cloudFraction: double.nan)).$1!.blocker,
            AuroraBlocker.none);
      });

      test('the level is identical in every blocker case', () {
        final AuroraLevel level = decide().$1!.level;
        for (final AuroraViewing v in const <AuroraViewing>[
          AuroraViewing(sunAltitudeDeg: -5),
          AuroraViewing(cloudFraction: 0.9),
          AuroraViewing(moonAltitudeDeg: 30, moonIlluminatedFraction: 1),
          AuroraViewing(zone: 9),
        ]) {
          expect(decide(viewing: v).$1!.level, level);
          expect(decide(viewing: v).$1!.kp, 4.67);
        }
      });
    });

    group('the viewing inputs only add a note', () {
      test('a viewing input that lands after the Kp reading changes only the blocker', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        final List<CurrentInput<AuroraReading>> seen = <CurrentInput<AuroraReading>>[];
        final CurrentInput<AuroraReading> first = await settled(c);
        c.listen(auroraInputStateProvider, (_, CurrentInput<AuroraReading> next) => seen.add(next));
        expect(first.value!.blocker, AuroraBlocker.none);
        final int requestsBefore = kpRequests();

        c.read(_viewingSource.notifier).state = const AuroraViewing(cloudFraction: 0.85);
        await pumpEventQueue();
        final AuroraReading second = c.read(auroraInputStateProvider).value!;
        expect(second.blocker, AuroraBlocker.cloud);
        expect(second.level, first.value!.level);
        expect(second.kp, first.value!.kp);

        c.read(_viewingSource.notifier).state = const AuroraViewing(cloudFraction: 0.85, sunAltitudeDeg: -3);
        await pumpEventQueue();
        expect(c.read(auroraInputStateProvider).value!.blocker, AuroraBlocker.daylight);

        expect(seen, isNotEmpty);
        expect(seen.every((CurrentInput<AuroraReading> s) => !s.isLoading && s.hasValue), isTrue,
            reason: 'the cell never returns to its loading variant');
        expect(kpRequests(), requestsBefore, reason: 'no second Kp request');
      });

      test('a viewing input that never arrives leaves the reading with no blocker', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        expect((await settled(c)).value!.blocker, AuroraBlocker.none);
      });

      group('derived from the real sources', () {
        ProviderContainer derived({
          CurrentInput<Weather>? weather,
          CurrentInput<MoonPhaseInfo>? moon,
          CurrentInput<AuroraAltitudes>? altitudes,
          VisibilityNotifier? zone,
        }) =>
            containerAt(tromso, handViewing: false, extra: <Override>[
              weatherInputStateProvider.overrideWithValue(weather ?? const CurrentInput<Weather>.pending(null)),
              moonPhaseStateProvider.overrideWithValue(moon ?? const CurrentInput<MoonPhaseInfo>.pending(null)),
              auroraAltitudesStateProvider.overrideWithValue(altitudes ?? const CurrentInput<AuroraAltitudes>.pending(null)),
              visibilityProvider.overrideWith((Ref ref) => zone ?? _ZoneAt(tromso, 4)),
            ]);
        CurrentInput<Weather> cloud(double percent) => CurrentInput<Weather>.ready(null, Weather(cloudCover: percent));
        CurrentInput<MoonPhaseInfo> lit(double f) =>
            CurrentInput<MoonPhaseInfo>.ready(null, MoonPhaseInfo(illumination: f, phaseAngle: 90));
        CurrentInput<AuroraAltitudes> sky({double? sun, double? moon}) => CurrentInput<AuroraAltitudes>.ready(
            null, AuroraAltitudes(sunAltitudeDeg: sun, moonAltitudeDeg: moon));

        Future<AuroraBlocker> blockerOf(ProviderContainer c) async => (await settled(c)).value!.blocker;

        test('cloud percent becomes a fraction: 80 is cloud, 70 is not', () async {
          kpOk();
          expect(await blockerOf(derived(weather: cloud(80), altitudes: sky(sun: -30))), AuroraBlocker.cloud);
          expect(await blockerOf(derived(weather: cloud(70), altitudes: sky(sun: -30))), AuroraBlocker.none);
        });

        test('Sun altitude -5 is daylight and -12 is not', () async {
          kpOk();
          expect(await blockerOf(derived(altitudes: sky(sun: -5))), AuroraBlocker.daylight);
          expect(await blockerOf(derived(altitudes: sky(sun: -12))), AuroraBlocker.none);
        });

        test('a bright Moon above the horizon is the Moon note', () async {
          kpOk();
          expect(await blockerOf(derived(moon: lit(0.8), altitudes: sky(sun: -30, moon: 20))), AuroraBlocker.moon);
          expect(await blockerOf(derived(moon: lit(0.8), altitudes: sky(sun: -30, moon: 0))), AuroraBlocker.none);
        });

        test('zone 7 is city lights and zone 6 is not', () async {
          kpOk();
          expect(await blockerOf(derived(altitudes: sky(sun: -30), zone: _ZoneAt(tromso, 7))), AuroraBlocker.zone);
          expect(await blockerOf(derived(altitudes: sky(sun: -30), zone: _ZoneAt(tromso, 6))), AuroraBlocker.none);
        });

        test('a pending, failed or absent source adds nothing and never fails the Kp reading', () async {
          kpOk();
          final ProviderContainer c = derived(
            weather: CurrentInput<Weather>.failed(null, StateError('weather down')),
            moon: CurrentInput<MoonPhaseInfo>.failed(null, StateError('moon down')),
            altitudes: CurrentInput<AuroraAltitudes>.failed(null, StateError('engine down')),
          );
          final CurrentInput<AuroraReading> state = await settled(c);
          expect(state.hasValue, isTrue);
          expect(state.value!.blocker, AuroraBlocker.none);
        });

        test('the viewing providers are not read while there is no Kp reading', () async {
          kpFails(FailureReason.offline);
          final ProviderContainer c = containerAt(tromso, extra: <Override>[
            auroraViewingProvider.overrideWith((Ref ref) => throw StateError('the viewing was read without a reading')),
          ]);
          final CurrentInput<AuroraReading> state = await settled(c);
          expect(state.hasValue, isFalse);
          expect(state.error, isA<AuroraUnavailableFailure>());
        });
      });
    });

    group('keyed', () {
      test('a new place is pending in the same frame and then reads its own bin', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        final CurrentInput<AuroraReading> first = await settled(c);
        expect(first.hasValue, isTrue);
        observer.select(reykjavik);
        final CurrentInput<AuroraReading> frame = c.read(auroraInputStateProvider);
        expect(frame.isLoading, isTrue, reason: 'the previous place never shows under the new one');
        expect(frame.key!.latitude, reykjavik.latitude);
        final CurrentInput<AuroraReading> next = await settled(c);
        expect(next.key!.latitude, reykjavik.latitude);
        expect(next.hasValue, isTrue);
      });

      test('a new hour is pending in the same frame', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        await settled(c);
        observer.selectDate(DateTime.utc(2026, 12, 13, 2));
        expect(c.read(auroraInputStateProvider).isLoading, isTrue);
        final CurrentInput<AuroraReading> next = await settled(c);
        expect(next.value!.binStart, DateTime.utc(2026, 12, 13));
      });

      test('a place that stops being eligible drops the key at once', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        await settled(c);
        observer.select(mumbai);
        expect(c.read(auroraInputKeyProvider), isNull);
        expect(c.read(auroraInputStateProvider).value, isNull);
        expect(c.read(auroraInputStateProvider).hasError, isFalse);
      });

      test('a reply for a superseded hour is discarded', () async {
        final Completer<DataEnvelope<KpForecast>> gate = Completer<DataEnvelope<KpForecast>>();
        scriptKp(() => gate.future);
        final ProviderContainer c = containerAt(tromso);
        await c.read(astrContextProvider.future);
        c.listen(auroraInputStateProvider, (_, __) {});
        unawaited(c.read(auroraInputResultProvider.future));
        await pumpEventQueue();
        observer.selectDate(DateTime.utc(2026, 12, 13, 14));
        gate.complete(okKp(kp: (int i) => i.toDouble() / 10));
        final CurrentInput<AuroraReading> state = await settled(c);
        expect(state.value!.binStart, DateTime.utc(2026, 12, 13, 12));
        expect(state.key!.instant, DateTime.utc(2026, 12, 13, 14));
        expect(kpRequests(), 1, reason: 'both hours share the one request');
      });
    });

    group('Retry', () {
      test('a Retry after a transport failure asks again and shows the reading', () async {
        kpFails(FailureReason.offline);
        final ProviderContainer c = containerAt(tromso);
        final CurrentInput<AuroraReading> failed = await settled(c);
        expect(auroraCanRetry(failed), isTrue);
        expect(kpRequests(), 1);

        kpOk();
        await retryAuroraIn(c);
        final CurrentInput<AuroraReading> after = await settled(c);
        expect(after.hasValue, isTrue);
        expect(kpRequests(), 2);
        expect(c.read(auroraRetryingProvider), isFalse);
      });

      test('while a Retry runs the state is pending, and it is released when it settles', () async {
        kpFails(FailureReason.offline);
        final ProviderContainer c = containerAt(tromso);
        await settled(c);
        final Completer<DataEnvelope<KpForecast>> gate = Completer<DataEnvelope<KpForecast>>();
        scriptKp(() => gate.future);
        final Future<void> retry = retryAuroraIn(c);
        await pumpEventQueue();
        expect(c.read(auroraRetryingProvider), isTrue);
        expect(c.read(auroraInputStateProvider).isLoading, isTrue);
        gate.complete(okKp());
        await retry;
        expect(c.read(auroraRetryingProvider), isFalse);
        expect((await settled(c)).hasValue, isTrue);
      });

      test('a Retry never skips a provider-side backoff', () async {
        kpFails(FailureReason.rateLimited);
        final ProviderContainer c = containerAt(tromso);
        await settled(c);
        expect(kpRequests(), 1);
        kpOk();
        await retryAuroraIn(c);
        expect(kpRequests(), 1, reason: 'a rate-limit wait is not a transport wait');
        expect((await settled(c)).hasValue, isFalse);
      });

      test('a Retry never skips the 60 minute due gate', () async {
        kpOk();
        final ProviderContainer c = containerAt(tromso);
        await settled(c);
        expect(kpRequests(), 1);
        now = t0.add(const Duration(minutes: 59));
        await retryAuroraIn(c);
        expect(kpRequests(), 1);
      });

      test('Retry is not offered for the uncovered hour', () async {
        kpOk();
        final CurrentInput<AuroraReading> state =
            await settled(containerAt(tromso, date: DateTime.utc(2026, 12, 20, 12)));
        expect(auroraCanRetry(state), isFalse);
      });

      test('a Retry while the result is still loading does nothing', () async {
        final Completer<DataEnvelope<KpForecast>> gate = Completer<DataEnvelope<KpForecast>>();
        scriptKp(() => gate.future);
        final ProviderContainer c = containerAt(tromso);
        await c.read(astrContextProvider.future);
        c.listen(auroraInputStateProvider, (_, __) {});
        await pumpEventQueue();
        await retryAuroraIn(c);
        expect(c.read(auroraRetryingProvider), isFalse);
        expect(kpRequests(), 1);
        gate.complete(okKp());
        await settled(c);
      });
    });
  });

}
