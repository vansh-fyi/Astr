// Aurora is a note beside the sky state, never an input to it (Phase 14.1, D-34), and it exists only where it can
// matter (D-40). These tests assert both, so a later change that lets aurora touch the verdict or reach an
// ineligible place fails the suite:
//
//  - skyVerdictResultProvider's value is equal with the aurora providers live and reading a Likely chance, a
//    failure, an ineligible place and a request that never answers;
//  - the aurora files import no sky model or verdict file, and no verdict, sky-model or best-window file imports an
//    aurora file (the verdict reads the solar flux input from space_weather_provider.dart through an import that
//    shows only that provider);
//  - nothing but the cache, the aurora providers and the eligible-only foreground tick asks for the Kp forecast;
//  - a scripted Tromso outage is a failed input with the unavailable words while Mumbai and Denpasar make no key and
//    no call.
//
// Offline: the Kp source and every other source is scripted, and no network or Worker is contacted.
import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_space_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_space_weather_source.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/aurora_words.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'sky_verdict_provider_test.dart' show FixedContext, FixedVisibility, PhaseEngine, TypedSky;

class _KpSource extends Mock implements ISpaceWeatherSource {}

const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
const GeoLocation tromso = GeoLocation(latitude: 69.65, longitude: 18.96);
const GeoLocation mumbai = GeoLocation(latitude: 19.08, longitude: 72.88);
const GeoLocation denpasar = GeoLocation(latitude: -8.65, longitude: 115.22);

/// The code of a Dart file with its comments removed, so a word in a comment is not a dependency.
String _code(String path) => File(path)
    .readAsLinesSync()
    .where((String l) => !l.trimLeft().startsWith('//'))
    .join('\n');

List<String> _importLines(String path) => File(path)
    .readAsLinesSync()
    .map((String l) => l.trim())
    .where((String l) => l.startsWith('import ') || l.startsWith('export ') || l.startsWith('show ') || l.startsWith('    show '))
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);

  final DateTime selected = DateTime.utc(2026, 10, 11, 21);
  const Provenance provenance = Provenance(provider: 'open-meteo', schemaVersion: 1);
  late DateTime now;
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late _KpSource source;
  late CachedSpaceWeatherRepository repo;
  int kpCalls = 0;

  KpForecast forecast(double kp) => KpForecast(<KpBin>[
        for (int i = 0; i < 40; i++)
          KpBin(start: DateTime.utc(2026, 10, 10).add(Duration(hours: 3 * i)), kp: kp, status: KpStatus.predicted),
      ]);
  void scriptKp(Future<DataEnvelope<KpForecast>> Function() build) => when(() => source.fetchKpForecast()).thenAnswer((_) {
        kpCalls++;
        return build();
      });
  void kpLikely() => scriptKp(
      () async => DataEnvelope<KpForecast>(availability: Availability.available, payload: forecast(9)));
  void kpOutage() => scriptKp(() async => const DataEnvelope<KpForecast>.failed(FailureReason.offline));

  DataEnvelope<WeatherForecast> weather() => DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <HourlyForecast>[
            for (int i = 0; i < 14; i++)
              HourlyForecast(
                  time: DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i)),
                  cloudCover: 5,
                  temperatureC: 10,
                  humidity: 50,
                  windSpeedKph: 5,
                  seeingScore: 5,
                  seeingLabel: 'Good'),
          ],
        ),
        provenance: provenance,
      );

  DataEnvelope<AirQualityForecast> airQuality() => DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <AirQualityHour>[
            for (int i = 0; i < 14; i++)
              AirQualityHour(time: DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i)), usAqi: 40, aod550: 0.1),
          ],
        ),
        provenance: provenance,
      );

  /// A container over the scripted sky, weather and zone of the verdict tests, at [place], with [extra] aurora
  /// overrides. The verdict and the aurora state are both listened to.
  ProviderContainer containerAt(GeoLocation place, {List<Override> extra = const <Override>[]}) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => FixedContext(AstrContext(selectedDate: selected, location: place))),
      observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
          availability: Availability.available,
          payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: provenance))),
      visibilityProvider.overrideWith((Ref ref) => FixedVisibility(VisibilityState(
          lightPollution: const LightPollution(
              visibilityIndex: 1,
              artificialRatio: 0.05,
              radiance: 0.05,
              mpsas: 21.9,
              source: LightPollutionSource.precise,
              zone: '1'),
          availability: Availability.available,
          location: place))),
      weatherForecastProvider.overrideWith((Ref ref) async => weather()),
      weatherSupportedWindowProvider
          .overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14))),
      observerClockProvider.overrideWithValue(() => now),
      airQualityForecastProvider.overrideWith((Ref ref) async => airQuality()),
      solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(TypedSky()),
      astroEngineProvider.overrideWithValue(PhaseEngine()),
      qualifiedAstroEngineProvider.overrideWithValue(PhaseEngine()),
      ...extra,
    ]);
    addTearDown(container.dispose);
    container.listen(skyVerdictStateProvider, (_, __) {});
    return container;
  }

  Future<CurrentInput<SkyVerdict>> verdictIn(ProviderContainer container) async {
    await container.read(astrContextProvider.future);
    await container.read(observerElevationProvider.future);
    for (int i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(skyVerdictResultProvider.future);
  }

  /// Every field the verdict, its window and its provenance carry, so equality is about the whole value.
  List<Object?> fields(CurrentInput<SkyVerdict> r) {
    final SkyVerdict v = r.value!;
    return <Object?>[
      v.state,
      // SkyCause has no value equality, so its four fields stand in for it.
      v.cause?.primary,
      v.cause?.lightLoss,
      v.cause?.moonLoss,
      v.cause?.hazeLoss,
      v.windowStart,
      v.windowEnd,
      v.now,
      v.darkHours,
      v.moonUpHours,
      v.aerosolDefaultedHours,
      v.naturalMean,
      v.naturalProvenance,
      v.airglowEstimated,
      r.availability,
      r.reason,
      r.limits,
      r.key,
    ];
  }

  Future<CurrentInput<AuroraReading>> auroraIn(ProviderContainer c) async {
    c.listen(auroraInputStateProvider, (_, __) {});
    for (int i = 0; i < 60; i++) {
      await c.read(auroraInputResultProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (!c.read(auroraInputStateProvider).isLoading) break;
    }
    return c.read(auroraInputStateProvider);
  }

  setUp(() async {
    now = selected;
    kpCalls = 0;
    directory = await Directory.systemTemp.createTemp('astr-aurora-independence-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('spaceWeatherCache');
    source = _KpSource();
    when(() => source.fetchSolarFlux30Day()).thenAnswer((_) async => const DataEnvelope<SolarFlux30Day>.failed(FailureReason.offline));
    kpOutage();
    repo = CachedSpaceWeatherRepository(inner: source, cacheBox: box, now: () => now);
  });
  tearDown(() async {
    repo.dispose();
    if (box.isOpen) await box.close();
    await directory.delete(recursive: true);
  });

  group('D-34: the verdict is unchanged by anything aurora', () {
    late List<Object?> baseline;

    setUp(() async {
      // The baseline never reads an aurora provider: the repository throws if anything asks it for space weather.
      final ProviderContainer c = containerAt(london, extra: <Override>[
        spaceWeatherRepositoryProvider.overrideWith((Ref ref) => throw StateError('aurora read in the baseline')),
      ]);
      baseline = fields(await verdictIn(c));
    });

    test('the scenario is a real verdict at a place where the aurora row exists', () {
      expect(AstrAuroraModel.eligible(london.latitude, london.longitude), isTrue);
      expect(baseline.first, isNotNull, reason: 'a sky state, so equality below is not two nulls');
    });

    test('a Likely reading: the aurora is live and the verdict is equal', () async {
      kpLikely();
      final ProviderContainer c = containerAt(london, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
      final CurrentInput<AuroraReading> aurora = await auroraIn(c);
      expect(aurora.value!.level, AuroraLevel.likely, reason: 'the aurora really is Likely here');
      expect(fields(await verdictIn(c)), baseline);
      expect(kpCalls, 1);
    });

    test('a failure: the aurora input failed and the verdict is equal', () async {
      kpOutage();
      final ProviderContainer c = containerAt(london, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
      final CurrentInput<AuroraReading> aurora = await auroraIn(c);
      expect(aurora.value, isNull);
      expect(aurora.error, isA<AuroraUnavailableFailure>());
      expect(fields(await verdictIn(c)), baseline);
    });

    test('an ineligible place: no aurora provider is read and the verdict is equal', () async {
      final ProviderContainer c = containerAt(london, extra: <Override>[
        auroraEligibleProvider.overrideWithValue(false),
        spaceWeatherRepositoryProvider.overrideWith((Ref ref) => throw StateError('aurora read for an ineligible place')),
      ]);
      expect(c.read(auroraInputKeyProvider), isNull);
      expect(c.read(auroraInputStateProvider).isLoading, isTrue);
      expect(fields(await verdictIn(c)), baseline);
      expect(kpCalls, 0);
    });

    test('a Kp request that never answers does not hold the verdict', () async {
      final Completer<DataEnvelope<KpForecast>> never = Completer<DataEnvelope<KpForecast>>();
      scriptKp(() => never.future);
      final ProviderContainer c = containerAt(london, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
      await c.read(astrContextProvider.future);
      c.listen(auroraInputStateProvider, (_, __) {});
      unawaited(c.read(auroraInputResultProvider.future));
      expect(fields(await verdictIn(c).timeout(const Duration(seconds: 5))), baseline);
      expect(c.read(auroraInputStateProvider).isLoading, isTrue);
    });
  });

  group('D-34: no import links aurora and the verdict', () {
    const List<String> auroraFiles = <String>[
      'lib/core/utils/astr_aurora_model.dart',
      'lib/features/dashboard/presentation/providers/space_weather_provider.dart',
      'lib/features/dashboard/presentation/widgets/aurora_words.dart',
    ];
    const List<String> verdictSide = <String>[
      'lib/core/utils/astr_sky_model.dart',
      'lib/features/dashboard/domain/logic/sky_verdict.dart',
      'lib/features/dashboard/presentation/providers/sky_verdict_provider.dart',
      'lib/features/dashboard/presentation/providers/night_window_provider.dart',
      'lib/features/dashboard/presentation/providers/prime_view_provider.dart',
      'lib/core/engine/prime_view_calculator.dart',
    ];

    for (final String path in auroraFiles) {
      test('$path imports no sky model, verdict or best-window file', () {
        final List<String> imports = _importLines(path);
        expect(imports, isNotEmpty);
        for (final String line in imports) {
          for (final String banned in <String>['astr_sky_model', 'sky_verdict', 'night_window', 'prime_view']) {
            expect(line, isNot(contains(banned)), reason: line);
          }
        }
      });
    }

    for (final String path in verdictSide) {
      test('$path imports no aurora file and names no aurora', () {
        expect(File(path).existsSync(), isTrue, reason: '$path must exist for this guard to mean anything');
        for (final String line in _importLines(path)) {
          expect(line, isNot(contains('astr_aurora_model')), reason: line);
          expect(line, isNot(contains('aurora_words')), reason: line);
        }
        expect(_code(path).toLowerCase(), isNot(contains('aurora')));
      });
    }

    test('the verdict provider reaches space_weather_provider.dart only for the solar flux input', () {
      final String code = File('lib/features/dashboard/presentation/providers/sky_verdict_provider.dart').readAsStringSync();
      final Iterable<RegExpMatch> imports = RegExp(r"import\s+'[^']*space_weather_provider\.dart'([^;]*);").allMatches(code);
      expect(imports, hasLength(1));
      expect(imports.single.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim(), 'show solarFluxInputProvider');
    });
  });

  group('D-40: nothing but the allowed callers asks for the Kp forecast', () {
    test('only the cache, the aurora providers and the eligible-only foreground tick name the Kp requests', () {
      final RegExp kpRequest = RegExp(r'\b(refreshKpDue|refreshKpForecast|getKpForecast|usableKpForecast|fetchKpForecast)\b');
      final Set<String> files = <String>{
        for (final FileSystemEntity f in Directory('lib').listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart') && kpRequest.hasMatch(_code(f.path))) f.path,
      };
      expect(files, <String>{
        'lib/features/dashboard/data/datasources/noaa_space_weather_service.dart',
        'lib/features/dashboard/data/repositories/cached_space_weather_repository.dart',
        'lib/features/dashboard/data/repositories/space_weather_repository_impl.dart',
        'lib/features/dashboard/domain/repositories/i_space_weather_source.dart',
        'lib/features/dashboard/presentation/providers/space_weather_provider.dart',
        'lib/my_app.dart',
      });
    });

    test('the foreground tick calls refreshKpDue only after reading auroraEligibleProvider', () {
      final String code = _code('lib/my_app.dart');
      final List<int> at = <int>[for (final RegExpMatch m in RegExp('refreshKpDue').allMatches(code)) m.start];
      expect(at, hasLength(1));
      final String before = code.substring((at.single - 300).clamp(0, code.length), at.single);
      expect(before, contains('auroraEligibleProvider'));
      expect(before, contains('if ('));
    });

    test('in the provider file the Kp requests sit after the eligibility key check', () {
      final String code = _code('lib/features/dashboard/presentation/providers/space_weather_provider.dart');
      final int result = code.indexOf('auroraInputResultProvider =');
      final int guard = code.indexOf('if (key == null || key.instant == null)', result);
      final int request = code.indexOf('getKpForecast()', result);
      expect(result, isNonNegative);
      expect(guard, greaterThan(result));
      expect(request, greaterThan(guard), reason: 'the eligibility and key check comes before any repository call');
      final int retry = code.indexOf('Future<void> retryAuroraIn');
      final int retryGuard = code.indexOf('if (container.read(auroraInputKeyProvider) == null) return;', retry);
      final int retryRequest = code.indexOf('refreshKpForecast(explicit: true)', retry);
      expect(retryGuard, greaterThan(retry));
      expect(retryRequest, greaterThan(retryGuard));
    });
  });

  group('a scripted Tromso outage', () {
    test('is a failed input with the unavailable words, while Mumbai and Denpasar make no key and no call', () async {
      kpOutage();
      final ProviderContainer tromsoContainer =
          containerAt(tromso, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
      final CurrentInput<AuroraReading> outage = await auroraIn(tromsoContainer);
      expect(outage.value, isNull);
      expect(outage.error, isA<AuroraUnavailableFailure>());
      final AuroraStatement? said = AuroraWords.statement(outage);
      expect(said!.text, 'Space weather not available');
      expect(said.canRetry, isTrue);
      expect(kpCalls, 1);

      for (final GeoLocation place in <GeoLocation>[mumbai, denpasar]) {
        final ProviderContainer c = containerAt(place, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
        await c.read(astrContextProvider.future);
        expect(c.read(auroraInputKeyProvider), isNull, reason: '$place');
        final CurrentInput<AuroraReading> state = c.read(auroraInputStateProvider);
        expect(state.isLoading, isTrue);
        expect(state.value, isNull);
        expect(state.hasError, isFalse, reason: 'an outage never makes an ineligible place show anything');
        expect(AuroraWords.statement(state), isNull);
        await retryAuroraIn(c);
        await c.read(auroraInputResultProvider.future);
      }
      expect(kpCalls, 1, reason: 'no request was made for an ineligible place by any path');
    });

    test('a Tromso reading of the same repository is the chance, not the outage', () async {
      kpLikely();
      final ProviderContainer c = containerAt(tromso, extra: <Override>[spaceWeatherRepositoryProvider.overrideWithValue(repo)]);
      final CurrentInput<AuroraReading> state = await auroraIn(c);
      expect(state.value!.level, AuroraLevel.likely);
      expect(AuroraWords.value(state.value!), 'Likely');
      expect(AuroraWords.detail(state.value!), 'Kp 9');
    });
  });
}
