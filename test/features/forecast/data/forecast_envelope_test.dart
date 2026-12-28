// The surviving forecast inputs (D-07/D-08, D-16 to D-20): the weather decision at a night is the
// shared WeatherGuidanceEligibility with the envelope's distinctions kept; the forecast key is the
// observing frame (the night in progress before local noon); the nights are civil dates at 22:00 in
// the place's zone, across daylight-saving changes. The legacy rating and its repository are gone
// (19-19, D-07). See docs/runtime-contracts.md, "Guidance eligibility" (Forecast).
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class FixedContext extends AstrContextNotifier {
  FixedContext(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tLondon = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
  const GeoLocation tMadrid = GeoLocation(latitude: 40.4, longitude: -3.7, name: 'Madrid');
  final DateTime tNow = DateTime.utc(2026, 11, 10, 15);
  // Today plus or minus 2 local days at London.
  final (DateTime, DateTime) tWindow = (DateTime.utc(2026, 11, 8), DateTime.utc(2026, 11, 13));
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1, upstreamId: '51.5:0.0');
  const ObserverInputKey tKey = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'forecast-test');

  AstrContext observer(GeoLocation place, DateTime selected) => AstrContext(selectedDate: selected, location: place);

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

  group('the forecast key and the nights', () {
    ProviderContainer container(AstrContext start) {
      final ProviderContainer c = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedContext(start)),
        observerClockProvider.overrideWithValue(() => tNow),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('before local noon the key is the night in progress and the rows start there (WR-09)', () async {
      // 01:00 on 11 November in London: the night that began on the evening of the 10th.
      final ProviderContainer c = container(observer(tLondon, DateTime.utc(2026, 11, 11, 1)));
      await c.read(astrContextProvider.future);
      expect(c.read(forecastInputKeyProvider)!.instant, DateTime.utc(2026, 11, 10));
      expect(c.read(forecastNightRowsProvider), <DateTime>[for (int d = 10; d <= 16; d++) DateTime.utc(2026, 11, d)],
          reason: 'seven nights from the 10th, none skipped');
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

    test('a minute tick inside the same frame keeps the key and the rows', () async {
      final ProviderContainer c = container(observer(tLondon, DateTime.utc(2026, 11, 11, 1)));
      await c.read(astrContextProvider.future);
      final ObserverInputKey? before = c.read(forecastInputKeyProvider);
      final List<DateTime> rows = c.read(forecastNightRowsProvider);
      (c.read(astrContextProvider.notifier) as FixedContext).select(observer(tLondon, DateTime.utc(2026, 11, 11, 1, 1)));
      expect(c.read(forecastInputKeyProvider), before);
      expect(c.read(forecastNightRowsProvider), rows);
    });

    test('a new place and a new date are a new key in the same frame', () async {
      final ProviderContainer c = container(observer(tLondon, tNow));
      await c.read(astrContextProvider.future);
      final ObserverInputKey? london = c.read(forecastInputKeyProvider);
      final FixedContext notifier = c.read(astrContextProvider.notifier) as FixedContext
        ..select(observer(tMadrid, tNow));
      expect(c.read(forecastInputKeyProvider), isNot(london));
      expect(c.read(forecastInputKeyProvider)!.latitude, tMadrid.latitude);
      notifier.select(observer(tMadrid, DateTime.utc(2026, 11, 13, 20)));
      expect(c.read(forecastNightRowsProvider).first, DateTime.utc(2026, 11, 13));
    });

    test('nights are civil dates at 22:00 in the place, across the autumn clock change', () async {
      // London changes clocks on 25 October 2026: 22:00 is 21:00 UTC before it and 22:00 UTC from it.
      final ProviderContainer c = container(observer(tLondon, DateTime.utc(2026, 10, 23, 15)));
      await c.read(astrContextProvider.future);
      final List<DateTime> nights = forecastNights(c.read(forecastInputKeyProvider)!);
      expect(nights.map((DateTime n) => n.toUtc()).toList(), <DateTime>[
        DateTime.utc(2026, 10, 23, 21),
        DateTime.utc(2026, 10, 24, 21),
        DateTime.utc(2026, 10, 25, 22),
        DateTime.utc(2026, 10, 26, 22),
        DateTime.utc(2026, 10, 27, 22),
        DateTime.utc(2026, 10, 28, 22),
        DateTime.utc(2026, 10, 29, 22),
      ]);
      expect(nights.map((DateTime n) => n.hour).toSet(), <int>{22}, reason: 'always 22:00 local');
      expect(nights.map((DateTime n) => n.day).toList(), <int>[23, 24, 25, 26, 27, 28, 29]);
    });

    test('each row reads its own 22:00 in the place, Madrid being an hour ahead of UTC in November', () async {
      final ProviderContainer c = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedContext(observer(tMadrid, tNow))),
        observerClockProvider.overrideWithValue(() => tNow),
        weatherForecastProvider.overrideWith((Ref ref) async => weather()),
        weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => tWindow),
      ]);
      addTearDown(c.dispose);
      await c.read(astrContextProvider.future);
      final DateTime first = c.read(forecastNightRowsProvider).first;
      expect(c.read(forecastNightRowProvider(first)).instant!.toUtc(), DateTime.utc(2026, 11, 10, 21));
    });
  });
}
