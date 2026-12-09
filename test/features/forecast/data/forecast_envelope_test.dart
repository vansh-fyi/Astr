// Forecast keeps each night's facts apart and withholds only what depends on
// a missing input (D-07/D-08, D-16 to D-20). The weather decision is the
// shared WeatherGuidanceEligibility; the zone decision is the shared
// VisibilityState.guidanceFor; a missing Moon is a failure, never 0%. See
// docs/runtime-contracts.md, "Guidance eligibility" (Forecast).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/forecast/data/repositories/forecast_repository.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/domain/logic/forecast_logic.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

/// Illumination 0.25 + (day % 5) / 10, never 0, so a failure cannot hide as
/// a real value; fails for the UTC days in [failOn].
class FakeEngine extends Fake implements IAstroEngine {
  FakeEngine({this.failOn = const <int>{}, this.failure = const CalculationFailure('kernel unavailable')});
  final Set<int> failOn;
  final Failure failure;

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async {
    final int day = time.toUtc().day;
    if (failOn.contains(day)) return Left<Failure, MoonPhaseInfo>(failure);
    return Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.25 + (day % 5) / 10, phaseAngle: 90));
  }
}

class _NoService extends Mock implements ILightPollutionService {}

class FixedVisibility extends VisibilityNotifier {
  FixedVisibility(VisibilityState value) : super(_NoService()) {
    state = value;
  }
}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  // London is on GMT in November, so 22:00 local is 22:00 UTC.
  const GeoLocation tLondon = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
  // Madrid is UTC+1 in November, so 22:00 local is 21:00 UTC.
  const GeoLocation tMadrid = GeoLocation(latitude: 40.4, longitude: -3.7, name: 'Madrid');
  final DateTime tNow = DateTime.utc(2026, 11, 10, 15);
  // Today ±2 local days at London.
  final (DateTime, DateTime) tWindow = (DateTime.utc(2026, 11, 8), DateTime.utc(2026, 11, 13));
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1, upstreamId: '51.5:0.0');
  const LightPollution tZone3 = LightPollution(
      visibilityIndex: 3, artificialRatio: 0.3, radiance: 0.3, mpsas: 21.2, source: LightPollutionSource.precise, zone: '3');
  const ObserverInputKey tKey = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'forecast-test');

  AstrContext observer(GeoLocation place, DateTime selected) =>
      AstrContext(selectedDate: selected, location: place);

  /// Hourly weather from [from] for [count] hours, all at [cloud] percent.
  DataEnvelope<WeatherForecast> weather({
    double cloud = 20,
    Availability availability = Availability.available,
    FailureReason? reason,
    DateTime? from,
    int count = 120,
    Set<DateTime> invalid = const <DateTime>{},
  }) =>
      DataEnvelope<WeatherForecast>(
        availability: availability,
        reason: reason,
        provenance: tProv,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 20),
          hours: <HourlyForecast>[
            for (int i = 0; i < count; i++)
              () {
                final DateTime t = (from ?? DateTime.utc(2026, 11, 8)).add(Duration(hours: i));
                return HourlyForecast(
                    time: t,
                    cloudCover: invalid.contains(t) ? 150 : cloud,
                    temperatureC: 8,
                    humidity: 70,
                    windSpeedKph: 6,
                    seeingScore: 5,
                    seeingLabel: 'Good',
                    weatherCode: 1,
                    lastUpdated: tNow);
              }(),
          ],
        ),
      );

  final List<DateTime> tNights = <DateTime>[for (int d = 10; d <= 16; d++) DateTime.utc(2026, 11, d, 22)];

  CurrentInput<ForecastWeather> readyWeather(double cloud) =>
      CurrentInput<ForecastWeather>.ready(tKey, ForecastWeather(cloudCover: cloud, weatherCode: 1),
          availability: Availability.available, provenance: tProv);

  group('ForecastRepository.getForecastData', () {
    final ForecastRepository repository = ForecastRepository(FakeEngine(failOn: <int>{12}), ForecastLogic());

    test('valid weather, Moon and zone keep the existing rating formula', () async {
      final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
          key: tKey,
          nights: tNights.take(2).toList(),
          weather: <CurrentInput<ForecastWeather>>[readyWeather(20), readyWeather(90)],
          zone: const ForecastZone.usable(3, availability: Availability.available));
      expect(result.availability, Availability.available);
      expect(result.provenance, tProv);
      final ForecastDayState first = result.payload!.first;
      expect(first.night, tNights.first);
      expect(first.weather.value!.cloudCover, 20);
      expect(first.moon.value, closeTo(0.25, 1e-9));
      expect(first.rating.value,
          ForecastLogic().calculateStarRating(cloudCoverAvg: 20, moonIllumination: 0.25, bortleScale: 3));
      expect(result.payload![1].rating.value,
          ForecastLogic().calculateStarRating(cloudCoverAvg: 90, moonIllumination: 0.35, bortleScale: 3));
    });

    test('a Moon failure is never 0% and withholds only that night', () async {
      final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
          key: tKey,
          nights: tNights.take(3).toList(),
          weather: <CurrentInput<ForecastWeather>>[readyWeather(20), readyWeather(20), readyWeather(20)],
          zone: const ForecastZone.usable(3));
      expect(result.payload, isNotNull, reason: 'a Moon failure must not fail the whole forecast');
      final List<ForecastDayState> days = result.payload!;
      expect(days.length, 3, reason: 'one bad night must not erase the others');
      final ForecastDayState bad = days[2];
      expect(bad.moon.hasValue, isFalse);
      expect(bad.moon.error, isA<CalculationFailure>());
      expect(bad.weather.value!.cloudCover, 20, reason: 'the night keeps its weather');
      expect(bad.rating.hasValue, isFalse);
      expect(bad.rating.isLoading, isFalse);
      expect(days[0].rating.hasValue, isTrue);
      expect(days[1].rating.hasValue, isTrue);
      expect(result.availability, Availability.partial);
    });

    test('an unsupported Moon date keeps the typed limit and independent weather', () async {
      const AstroDateUnsupportedFailure failure = AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai);
      final ForecastRepository repository = ForecastRepository(FakeEngine(failOn: <int>{12}, failure: failure), ForecastLogic());
      final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
          key: tKey,
          nights: tNights.take(3).toList(),
          weather: <CurrentInput<ForecastWeather>>[readyWeather(20), readyWeather(20), readyWeather(20)],
          zone: const ForecastZone.usable(3));
      final ForecastDayState day = result.payload!.last;
      const InputLimit limit = InputLimit(GuidanceInput.moonPhase, InputLimitation.unsupported, retryable: false);
      expect(day.moon.error, same(failure));
      expect(day.moon.availability, Availability.missingCoverage);
      expect(day.moon.reason, FailureReason.unsupportedRequest);
      expect(day.moon.limits, <InputLimit>[limit]);
      expect(day.rating.limits, <InputLimit>[limit]);
      expect(day.rating.retryable, isFalse);
      expect(day.rating.value, isNull);
      expect(day.weather.value!.cloudCover, 20);
      expect(result.payload!.first.rating.hasValue, isTrue);
    });

    test('a Moon calculation failure is retryable only when its typed outcome is recoverable', () async {
      Future<ForecastDayState> nightWith(Failure failure) async {
        final ForecastRepository repository =
            ForecastRepository(FakeEngine(failOn: <int>{12}, failure: failure), ForecastLogic());
        final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
            key: tKey,
            nights: tNights.take(3).toList(),
            weather: <CurrentInput<ForecastWeather>>[readyWeather(20), readyWeather(20), readyWeather(20)],
            zone: const ForecastZone.usable(3));
        return result.payload!.last;
      }

      final ForecastDayState recoverable = await nightWith(
          const AstroCalculationFailure('Kernel read failed', AstronomyFailureKind.kernelLoad, recoverable: true));
      expect(recoverable.moon.limits,
          <InputLimit>[const InputLimit(GuidanceInput.moonPhase, InputLimitation.calculationFailed, retryable: true)]);
      expect(recoverable.moon.availability, Availability.unavailable);
      expect(recoverable.moon.reason, isNull, reason: 'a failed calculation is not an unsupported request');
      expect(recoverable.rating.retryable, isTrue);
      expect(recoverable.weather.value!.cloudCover, 20, reason: 'the weather stays beside the failed Moon');

      final ForecastDayState lasting = await nightWith(
          const AstroCalculationFailure('Kernel malformed', AstronomyFailureKind.kernelLoad, recoverable: false));
      expect(lasting.moon.limits.single.retryable, isFalse);
      expect(lasting.rating.retryable, isFalse, reason: 'Retry cannot help a lasting failure');

      final ForecastDayState untyped = await nightWith(const CalculationFailure('Moon illumination out of range.'));
      expect(untyped.moon.limits.single.limitation, InputLimitation.calculationFailed);
      expect(untyped.moon.limits.single.retryable, isFalse);
    });

    test('unavailable weather keeps the Moon and withholds the rating with the weather limit', () async {
      const InputLimit offline = InputLimit(GuidanceInput.weather, InputLimitation.retrievalFailed, retryable: true);
      final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
          key: tKey,
          nights: <DateTime>[tNights.first],
          weather: <CurrentInput<ForecastWeather>>[
            const CurrentInput<ForecastWeather>.failed(tKey, null,
                availability: Availability.unavailable,
                reason: FailureReason.offline,
                limits: <InputLimit>[offline]),
          ],
          zone: const ForecastZone.usable(3));
      expect(result.payload, hasLength(1), reason: 'a night without weather keeps its Moon');
      final ForecastDayState day = result.payload!.single;
      expect(day.moon.value, closeTo(0.25, 1e-9));
      expect(day.weather.reason, FailureReason.offline);
      expect(day.rating.hasValue, isFalse);
      expect(day.rating.limits, <InputLimit>[offline]);
      expect(day.rating.retryable, isTrue);
    });

    test('a withheld zone is never Zone 1: facts stay, ratings carry the zone limit', () async {
      const InputLimit noZone = InputLimit(GuidanceInput.lightPollution, InputLimitation.unsupported, retryable: false);
      final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
          key: tKey,
          nights: tNights.take(2).toList(),
          weather: <CurrentInput<ForecastWeather>>[readyWeather(5), readyWeather(5)],
          zone: const ForecastZone.withheld(noZone, availability: Availability.missingCoverage));
      expect(result.payload, hasLength(2), reason: 'a zone outage must not hide the facts');
      for (final ForecastDayState day in result.payload!) {
        expect(day.weather.hasValue, isTrue);
        expect(day.moon.hasValue, isTrue);
        expect(day.rating.hasValue, isFalse);
        expect(day.rating.limits, <InputLimit>[noZone]);
        expect(day.rating.retryable, isFalse);
      }
    });

    test('pending inputs leave the rating pending while ready facts show', () async {
      final DataEnvelope<List<ForecastDayState>> pendingZone = await repository.getForecastData(
          key: tKey,
          nights: <DateTime>[tNights.first],
          weather: <CurrentInput<ForecastWeather>>[readyWeather(5)],
          zone: const ForecastZone.pending());
      expect(pendingZone.payload, hasLength(1), reason: 'a pending zone must not hide the facts');
      expect(pendingZone.payload!.single.rating.isLoading, isTrue);
      expect(pendingZone.payload!.single.weather.hasValue, isTrue);

      final DataEnvelope<List<ForecastDayState>> pendingWeather = await repository.getForecastData(
          key: tKey,
          nights: <DateTime>[tNights.first],
          weather: const <CurrentInput<ForecastWeather>>[CurrentInput<ForecastWeather>.pending(tKey)],
          zone: const ForecastZone.usable(3));
      expect(pendingWeather.payload, hasLength(1), reason: 'pending weather must not hide the Moon');
      final ForecastDayState day = pendingWeather.payload!.single;
      expect(day.weather.isLoading, isTrue);
      expect(day.moon.hasValue, isTrue, reason: 'astronomy never waits for weather');
      expect(day.rating.isLoading, isTrue);
    });
  });

  group('forecastWeatherAt keeps the envelope distinctions', () {
    final DateTime night = DateTime.utc(2026, 11, 10, 22);
    CurrentInput<ForecastWeather> at(CurrentInput<DataEnvelope<WeatherForecast>> input, {DateTime? when}) =>
        forecastWeatherAt(key: tKey, weather: input, night: when ?? night, now: tNow, supported: tWindow);
    CurrentInput<DataEnvelope<WeatherForecast>> ready(DataEnvelope<WeatherForecast> e) =>
        CurrentInput<DataEnvelope<WeatherForecast>>.ready(tKey, e, availability: e.availability, reason: e.reason);

    final List<(String, CurrentInput<DataEnvelope<WeatherForecast>>, DateTime?, InputLimitation?, bool)> cases =
        <(String, CurrentInput<DataEnvelope<WeatherForecast>>, DateTime?, InputLimitation?, bool)>[
      ('covered valid hour', ready(weather()), null, null, false),
      ('stale but covered hour stays usable', ready(weather(availability: Availability.stale)), null, null, false),
      ('failed refresh that kept the hours stays usable',
          ready(weather(availability: Availability.stale, reason: FailureReason.offline)), null, null, false),
      ('offline with nothing retained',
          ready(const DataEnvelope<WeatherForecast>.failed(FailureReason.offline)), null, InputLimitation.retrievalFailed, true),
      ('denied', ready(const DataEnvelope<WeatherForecast>.failed(FailureReason.denied)), null,
          InputLimitation.retrievalFailed, false),
      ('corrupt cache',
          ready(const DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse, availability: Availability.corrupt)),
          null, InputLimitation.corrupt, true),
      ('missing coverage',
          ready(const DataEnvelope<WeatherForecast>.failed(FailureReason.unsupportedRequest,
              availability: Availability.missingCoverage)),
          null, InputLimitation.unsupported, false),
      ('night beyond the retained window, even with hours', ready(weather(count: 240)), DateTime.utc(2026, 11, 14, 22),
          InputLimitation.unsupported, false),
      ('hour missing inside the window', ready(weather(count: 24)), null, InputLimitation.notCovered, true),
      ('invalid values', ready(weather(invalid: <DateTime>{DateTime.utc(2026, 11, 10, 22)})), null,
          InputLimitation.invalidValues, true),
    ];
    for (final (String name, CurrentInput<DataEnvelope<WeatherForecast>> input, DateTime? instant,
        InputLimitation? limitation, bool retryable) in cases) {
      test(name, () {
        final CurrentInput<ForecastWeather> result = at(input, when: instant);
        if (limitation == null) {
          expect(result.value, const ForecastWeather(cloudCover: 20, weatherCode: 1));
          expect(result.availability, input.value!.availability);
          expect(result.reason, input.value!.reason);
          expect(result.provenance, tProv);
        } else {
          expect(result.hasValue, isFalse, reason: 'never a default cloud value');
          expect(result.limits, hasLength(1), reason: 'the limitation is kept');
          expect(result.limits.single.limitation, limitation);
          expect(result.limits.single.retryable, retryable);
          expect(result.availability, input.value!.availability);
          expect(result.reason, input.value!.reason);
        }
      });
    }

    test('pending weather is pending, and a thrown error is a failure with no limit', () {
      expect(at(const CurrentInput<DataEnvelope<WeatherForecast>>.pending(tKey)).isLoading, isTrue);
      final CurrentInput<ForecastWeather> thrown =
          at(CurrentInput<DataEnvelope<WeatherForecast>>.failed(tKey, StateError('boom')));
      expect(thrown.hasValue, isFalse);
      expect(thrown.error, isA<StateError>());
      expect(thrown.limits, isEmpty);
    });
  });

  group('forecast providers', () {
    late Map<String, Completer<DataEnvelope<WeatherForecast>>> replies;
    late DataEnvelope<WeatherForecast> Function(GeoLocation) answer;
    late bool deferred;

    ProviderContainer container(AstrContext start, {VisibilityState? zone, Set<int> moonFails = const <int>{}}) {
      final ProviderContainer c = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedContext(start)),
        weatherForecastProvider.overrideWith((Ref ref) async {
          final AstrContext context = await ref.watch(astrContextProvider.future);
          if (!deferred) return answer(context.location);
          return replies.putIfAbsent(context.location.name!, Completer<DataEnvelope<WeatherForecast>>.new).future;
        }),
        weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => tWindow),
        observerClockProvider.overrideWithValue(() => tNow),
        visibilityProvider.overrideWith((Ref ref) => FixedVisibility(zone ??
            VisibilityState(lightPollution: tZone3, availability: Availability.available, location: tLondon))),
        astroEngineProvider.overrideWithValue(FakeEngine(failOn: moonFails)),
      ]);
      addTearDown(c.dispose);
      c.listen<CurrentInput<List<ForecastDayState>>>(forecastStateProvider, (_, __) {}, fireImmediately: true);
      return c;
    }

    Future<void> settle() async {
      for (int i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    setUp(() {
      replies = <String, Completer<DataEnvelope<WeatherForecast>>>{};
      answer = (GeoLocation _) => weather();
      deferred = false;
    });

    test('seven nights from the selected night at 22:00 in the place, each with its own facts', () async {
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      await settle();
      final CurrentInput<List<ForecastDayState>> state = c.read(forecastStateProvider);
      final List<ForecastDayState> days = state.value!;
      expect(days.map((ForecastDayState d) => d.night.toUtc()), tNights);
      // Weather covers today, tomorrow and the day after; later nights keep the Moon.
      expect(days.take(3).every((ForecastDayState d) => d.rating.hasValue), isTrue);
      for (final ForecastDayState d in days.skip(3)) {
        expect(d.moon.hasValue, isTrue);
        expect(d.weather.limits.single.limitation, InputLimitation.unsupported);
        expect(d.rating.hasValue, isFalse);
        expect(d.rating.retryable, isFalse, reason: 'unsupported coverage is not an outage');
      }
    });

    test('before local noon the key is the night in progress and the list starts there (WR-09)', () async {
      // 01:00 on 11 November in London: the night that began on the evening of the 10th.
      final DateTime early = DateTime.utc(2026, 11, 11, 1);
      final ProviderContainer c = container(observer(tLondon, early));
      await c.read(astrContextProvider.future);
      await settle();
      expect(c.read(forecastInputKeyProvider)!.instant, DateTime.utc(2026, 11, 10));
      final List<ForecastDayState> days = c.read(forecastStateProvider).value!;
      expect(days.map((ForecastDayState d) => d.night.toUtc()), tNights, reason: 'seven nights from the 10th, none skipped');
      expect(days.first.night.toUtc(), DateTime.utc(2026, 11, 10, 22));
      expect(days.first.weather.value!.cloudCover, 20, reason: 'the night in progress is inside the supported window');
      expect(days.first.rating.hasValue, isTrue, reason: 'and rates normally');
    });

    test('the key moves to the new frame at 12:00 local, not before', () async {
      Future<DateTime?> instantAt(DateTime selected) async {
        final ProviderContainer c = container(observer(tLondon, selected));
        await c.read(astrContextProvider.future);
        return c.read(forecastInputKeyProvider)!.instant;
      }

      expect(await instantAt(DateTime.utc(2026, 11, 11, 11, 59)), DateTime.utc(2026, 11, 10));
      expect(await instantAt(DateTime.utc(2026, 11, 11, 12)), DateTime.utc(2026, 11, 11));
      expect(await instantAt(DateTime.utc(2026, 11, 11, 15)), DateTime.utc(2026, 11, 11), reason: 'after noon is unchanged');
    });

    test('a minute tick inside the same frame keeps the key', () async {
      final ProviderContainer c = container(observer(tLondon, DateTime.utc(2026, 11, 11, 1)));
      await c.read(astrContextProvider.future);
      final ObserverInputKey? before = c.read(forecastInputKeyProvider);
      (c.read(astrContextProvider.notifier) as FixedContext).select(observer(tLondon, DateTime.utc(2026, 11, 11, 1, 1)));
      expect(c.read(forecastInputKeyProvider), before);
    });

    test('an unsupported selected date stays selected and keeps its astronomy', () async {
      final DateTime far = DateTime.utc(2026, 11, 19, 20);
      final ProviderContainer c = container(observer(tLondon, far));
      await c.read(astrContextProvider.future);
      await settle();
      final List<ForecastDayState> days = c.read(forecastStateProvider).value!;
      expect(days.first.night.toUtc(), DateTime.utc(2026, 11, 19, 22));
      expect(days.every((ForecastDayState d) => d.moon.hasValue), isTrue);
      expect(days.every((ForecastDayState d) => d.weather.limits.single.limitation == InputLimitation.unsupported),
          isTrue);
      expect(c.read(astrContextProvider).value!.selectedDate, far, reason: 'never clamped to the weather window');
    });

    test('a stale envelope is usable and a zone outage never becomes Zone 1', () async {
      answer = (GeoLocation _) => weather(availability: Availability.stale, reason: FailureReason.offline);
      final ProviderContainer c = container(observer(tLondon, tNow),
          zone: VisibilityState(
              lightPollution: LightPollution.unknown(),
              availability: Availability.unavailable,
              reason: FailureReason.timeout,
              location: tLondon));
      await c.read(astrContextProvider.future);
      await settle();
      final CurrentInput<List<ForecastDayState>> state = c.read(forecastStateProvider);
      expect(state.hasValue, isTrue, reason: 'a zone outage must not fail the forecast');
      final ForecastDayState today = state.value!.first;
      expect(today.weather.value!.cloudCover, 20);
      expect(today.weather.availability, Availability.stale);
      expect(today.weather.reason, FailureReason.offline);
      expect(today.rating.hasValue, isFalse);
      expect(today.rating.limits,
          const <InputLimit>[InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true)]);
    });

    test('astronomy does not wait for the weather', () async {
      deferred = true;
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      await settle();
      final CurrentInput<List<ForecastDayState>> state = c.read(forecastStateProvider);
      expect(state.hasValue, isTrue, reason: 'astronomy must not wait for the weather');
      final List<ForecastDayState> days = state.value!;
      expect(days.every((ForecastDayState d) => d.moon.hasValue), isTrue);
      expect(days.every((ForecastDayState d) => d.weather.isLoading && d.rating.isLoading), isTrue);
    });

    test('a new place is pending in the same frame and a late reply for the old place never shows', () async {
      deferred = true;
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      await settle();
      expect(c.read(forecastStateProvider).hasValue, isTrue);

      final FixedContext notifier = c.read(astrContextProvider.notifier) as FixedContext;
      notifier.select(observer(tMadrid, tNow));
      final CurrentInput<List<ForecastDayState>> first = c.read(forecastStateProvider);
      expect(first.isLoading, isTrue, reason: "London's nights must not show under Madrid");
      expect(first.key!.latitude, tMadrid.latitude);

      // London's weather answers late; it must never enter Madrid's forecast.
      replies['London']!.complete(weather(cloud: 0));
      await settle();
      List<ForecastDayState> days = c.read(forecastStateProvider).value!;
      expect(days.first.night.toUtc(), DateTime.utc(2026, 11, 10, 21));
      expect(days.every((ForecastDayState d) => d.weather.isLoading), isTrue);

      replies['Madrid']!.complete(weather(cloud: 80, from: DateTime.utc(2026, 11, 7, 23)));
      await settle();
      days = c.read(forecastStateProvider).value!;
      expect(days.first.weather.value!.cloudCover, 80);
    });

    test('a new date is pending in the same frame and then starts at that night', () async {
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      await settle();
      final FixedContext notifier = c.read(astrContextProvider.notifier) as FixedContext;
      notifier.select(observer(tLondon, DateTime.utc(2026, 11, 11, 20)));
      expect(c.read(forecastStateProvider).isLoading, isTrue);
      await settle();
      expect(c.read(forecastStateProvider).value!.first.night.toUtc(), DateTime.utc(2026, 11, 11, 22));
    });

    test('recovered weather replaces the limit quietly for the same key', () async {
      DataEnvelope<WeatherForecast> current = const DataEnvelope<WeatherForecast>.failed(FailureReason.offline);
      answer = (GeoLocation _) => current;
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      await settle();
      expect(c.read(forecastStateProvider).value, isNotEmpty, reason: 'offline weather must keep the nights');
      ForecastDayState today = c.read(forecastStateProvider).value!.first;
      expect(today.rating.limits.single.limitation, InputLimitation.retrievalFailed);
      expect(today.moon.hasValue, isTrue);

      current = weather();
      c.invalidate(weatherForecastProvider);
      final CurrentInput<List<ForecastDayState>> during = c.read(forecastStateProvider);
      expect(during.isLoading, isFalse, reason: 'a same-key reload is quiet');
      await settle();
      today = c.read(forecastStateProvider).value!.first;
      expect(today.rating.hasValue, isTrue);
      expect(today.weather.reason, isNull, reason: 'a recovered result carries no old reason');
    });
  });
}
