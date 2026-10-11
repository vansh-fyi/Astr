import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class WeatherMock extends Mock implements IWeatherRepository {}
class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override Future<AstrContext> build() async => context;
}
void main() {
  const GeoLocation location = GeoLocation(latitude: 0, longitude: 0);
  final DateTime selected = DateTime.utc(2026, 10, 12, 21, 30);
  HourlyForecast hour(DateTime time, double cloud) => HourlyForecast(time: time, cloudCover: cloud,
    temperatureC: 10, humidity: 50, windSpeedKph: 5, seeingScore: 3, seeingLabel: 'Fair');
  Future<Weather> load(List<HourlyForecast> hours) {
    final WeatherMock source = WeatherMock();
    when(() => source.getHourlyForecast(location)).thenAnswer((_) async => Right(hours));
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => FixedContext(AstrContext(selectedDate: selected, location: location))),
      weatherRepositoryProvider.overrideWithValue(source),
    ]);
    addTearDown(container.dispose);
    return container.read(weatherProvider.future);
  }
  test('selects the matching hour, never the first returned hour', () async {
    final Weather weather = await load(<HourlyForecast>[hour(DateTime.utc(2026, 10, 11), 0), hour(DateTime.utc(2026, 10, 12, 21), 80)]);
    expect(weather.cloudCover, 80);
  });
  test('missing selected time is unavailable, not a different day or clear sky', () async {
    await expectLater(load(<HourlyForecast>[hour(DateTime.utc(2026, 10, 11), 0)]), throwsA(isA<CacheFailure>()));
  });
  test('empty successful provider response is unavailable', () async {
    await expectLater(load(<HourlyForecast>[]), throwsA(isA<CacheFailure>()));
  });
}
