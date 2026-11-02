import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_card.dart';
import 'package:flutter/material.dart';
import 'package:mocktail/mocktail.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/darkness_provider.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';

class MockWeatherNotifier extends AsyncNotifier<Weather>
    implements WeatherNotifier {
  @override
  Future<Weather> build() async {
    return const Weather(cloudCover: 10);
  }

  @override
  Future<void> refresh() async {}
}

class FakeObjectDetailNotifier extends ObjectDetailNotifier {
  FakeObjectDetailNotifier(CelestialObject object)
      : super(
          _FakeCatalogRepository(object),
          _FakeRef(),
          '',
        );
}

class _FakeCatalogRepository implements ICatalogRepository {
  _FakeCatalogRepository(this._object);
  final CelestialObject _object;

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async {
    return Right(_object);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async {
    return Right(<CelestialObject>[_object]);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
      CelestialType type) async {
    return Right(<CelestialObject>[_object]);
  }
}

class _FakeRef implements Ref {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this.location);
  final GeoLocation location;
  @override
  Future<AstrContext> build() async => AstrContext(
      selectedDate: DateTime.utc(2025, 1, 1, 20), location: location);

  void select(GeoLocation next) => state = AsyncData<AstrContext>(
      AstrContext(selectedDate: DateTime.utc(2025, 1, 1, 20), location: next));
}

class ControlledWeather extends WeatherNotifier {
  final Map<double, Completer<Weather>> requests =
      <double, Completer<Weather>>{};

  @override
  Future<Weather> build() {
    final AstrContext observer = ref.watch(astrContextProvider).requireValue;
    return (requests[observer.location.latitude] ??= Completer<Weather>())
        .future;
  }
}

class FailingWeather extends AsyncNotifier<Weather> implements WeatherNotifier {
  @override
  Future<Weather> build() async => throw Exception('offline');
  @override
  Future<void> refresh() async {}
}

class RetryWeatherRepository extends Mock implements IWeatherRepository {}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final CelestialObject sunObject = CelestialObject(
      id: 'sun',
      name: 'Sun',
      type: CelestialType.star,
      iconPath: '',
      magnitude: -26.74);
  final CelestialObject moonObject = CelestialObject(
      id: 'moon',
      name: 'Moon',
      type: CelestialType.satellite,
      iconPath: '',
      magnitude: -12.74);
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

  Future<void> pump(
    WidgetTester tester, {
    GeoLocation observer = london,
    AsyncNotifier<Weather> Function()? weather,
    Override? verdict,
    FixedObserver? selection,
    IWeatherRepository? repository,
    bool useRealWeather = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          nightWindowProvider.overrideWith((Ref ref) async => NoNight(
              civilDate: DateTime(2025),
              frameStart: DateTime(2025),
              frameEnd: DateTime(2025, 1, 2))),
          if (!useRealWeather)
            hourlyForecastProvider
                .overrideWith((Ref ref) async => <HourlyForecast>[]),
          if (repository != null)
            weatherRepositoryProvider.overrideWithValue(repository),
          darknessProvider
              .overrideWithValue(const AsyncValue<DarknessState>.loading()),
          astrContextProvider
              .overrideWith(() => selection ?? FixedObserver(observer)),
          weatherProvider.overrideWith(weather as WeatherNotifier Function()? ??
              MockWeatherNotifier.new),
          verdict ??
              skyVerdictResultProvider.overrideWith((Ref ref) async =>
                  CurrentInput<SkyVerdict>.ready(
                      ref.watch(skyVerdictInputKeyProvider),
                      const SkyVerdict(
                          state: null,
                          cause: null,
                          windowStart: null,
                          windowEnd: null,
                          now: null,
                          darkHours: 8,
                          moonUpHours: 3),
                      availability: Availability.available)),
          objectDetailNotifierProvider.overrideWith((Ref ref, String id) =>
              FakeObjectDetailNotifier(id == 'sun' ? sunObject : moonObject)),
          riseSetProvider.overrideWith(
              (Ref ref, CelestialObject object) async => <String, DateTime?>{
                    'rise': DateTime.utc(2025, 1, 1, 6),
                    'set': DateTime.utc(2025, 1, 1, 18),
                  }),
        ],
        child: const MaterialApp(
            home:
                Scaffold(body: SingleChildScrollView(child: ConditionsCard()))),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
      'cloud Retry calls weather refresh and reveals recovered measurement',
      (WidgetTester tester) async {
    final RetryWeatherRepository source = RetryWeatherRepository();
    final Completer<List<HourlyForecast>> fetched =
        Completer<List<HourlyForecast>>();
    int attempts = 0;
    when(() => source.getHourlyForecast(london)).thenAnswer((_) async {
      attempts++;
      return attempts == 1
          ? const Left<Failure, List<HourlyForecast>>(
              TimeoutFailure('Timed out'))
          : Right<Failure, List<HourlyForecast>>(await fetched.future);
    });
    await pump(tester,
        weather: WeatherNotifier.new, repository: source, useRealWeather: true);
    expect(find.text('Weather request timed out'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('!'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(attempts, 2, reason: 'Retry must issue a new repository fetch');
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    fetched.complete(<HourlyForecast>[
      HourlyForecast(
          time: DateTime.utc(2025, 1, 1, 20),
          cloudCover: 0,
          temperatureC: 10,
          humidity: 50,
          windSpeedKph: 5,
          seeingScore: 3,
          seeingLabel: 'Fair')
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets(
      'shows the night facts, cloud cover and the four times in the observer zone',
      (WidgetTester tester) async {
    await pump(tester);
    expect(find.text('Tonight'), findsOneWidget);
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget);
    expect(find.text('Cloud Cover'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    for (final String label in <String>[
      'SUNRISE',
      'SUNSET',
      'MOONRISE',
      'MOONSET'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('06:00'), findsNWidgets(2));
    expect(find.text('18:00'), findsNWidgets(2));
  });

  testWidgets('a remote place shows its own local time, not the phone time',
      (WidgetTester tester) async {
    await pump(tester, observer: delhi);
    expect(find.text('11:30'), findsNWidgets(2));
    expect(find.text('23:30'), findsNWidgets(2));
  });

  testWidgets('without sky data it says so instead of implying clear skies',
      (WidgetTester tester) async {
    await pump(tester,
        verdict: skyVerdictResultProvider.overrideWith((Ref ref) async =>
            CurrentInput<SkyVerdict>.failed(
                ref.watch(skyVerdictInputKeyProvider), null,
                availability: Availability.missingCoverage,
                limits: const <InputLimit>[
                  InputLimit(GuidanceInput.lightPollution,
                      InputLimitation.unsupported,
                      retryable: false)
                ])));
    expect(find.text('Sky data is missing'), findsOneWidget);
    expect(find.textContaining('Clear'), findsNothing);
  });

  testWidgets('a weather failure shows the cloud bar error, not 0%',
      (WidgetTester tester) async {
    await pump(tester, weather: FailingWeather.new);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets(
      'new observer hides old cloud in the first frame and rejects late A',
      (WidgetTester tester) async {
    final FixedObserver selection = FixedObserver(london);
    final ControlledWeather weather = ControlledWeather();
    await pump(tester, selection: selection, weather: () => weather);
    weather.requests[london.latitude]!.complete(const Weather(cloudCover: 25));
    await tester.pump();
    await tester.pump();
    expect(find.text('25%'), findsOneWidget);

    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(ConditionsCard)));
    weather.requests[london.latitude] = Completer<Weather>();
    container.invalidate(weatherProvider);
    await tester.pump();
    expect(find.text('25%'), findsOneWidget,
        reason: 'same-input refresh remains quiet');
    selection.select(delhi);
    await tester.pump();
    expect(find.text('25%'), findsNothing,
        reason: 'B must not inherit A cloud');
    expect(find.text('Cloud Cover'), findsOneWidget);
    weather.requests[london.latitude]!.complete(const Weather(cloudCover: 80));
    await tester.pump();
    expect(find.text('80%'), findsNothing);
    weather.requests[delhi.latitude]!.complete(const Weather(cloudCover: 0));
    await tester.pump();
    await tester.pump();
    expect(find.text('0%'), findsOneWidget,
        reason: 'genuine zero remains measured data');
    expect(find.text('Updating'), findsNothing);
  });

  testWidgets('Explore opens the shared atmospherics sheet',
      (WidgetTester tester) async {
    await pump(tester);
    await tester.tap(find.text('Explore'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(AstrSheet), findsOneWidget);
    expect(find.text('Atmospherics'), findsOneWidget);
  });
}
