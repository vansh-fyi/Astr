// Tests observerElevationProvider: elevation comes from the weather grid with
// its provenance, and is unavailable rather than sea level when absent.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const Provenance tProvenance = Provenance(provider: 'open-meteo', schemaVersion: 1, upstreamId: '51.48:0.0');

  Future<DataEnvelope<ObserverElevation>> elevationFor(DataEnvelope<WeatherForecast> forecast) async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      weatherForecastProvider.overrideWith((Ref ref) async => forecast),
    ]);
    addTearDown(container.dispose);
    return container.read(observerElevationProvider.future);
  }

  test('uses the grid elevation with the forecast provenance, even when weather is stale', () async {
    final DataEnvelope<ObserverElevation> result = await elevationFor(const DataEnvelope<WeatherForecast>(
      availability: Availability.stale,
      payload: WeatherForecast(hours: [], grid: WeatherGrid(latitude: 51.48, longitude: 0, elevationM: 24)),
      provenance: tProvenance,
    ));
    expect(result.availability, Availability.available);
    expect(result.payload, const ObserverElevation(metres: 24, source: ElevationSource.weatherGrid, provenance: tProvenance));
  });

  test('unknown grid elevation is unavailable, not zero', () async {
    final DataEnvelope<ObserverElevation> result = await elevationFor(const DataEnvelope<WeatherForecast>(
      availability: Availability.available,
      payload: WeatherForecast(hours: [], grid: WeatherGrid(latitude: 51.48, longitude: 0)),
      provenance: tProvenance,
    ));
    expect(result.availability, Availability.unavailable);
    expect(result.payload, isNull);
  });

  test('a weather failure passes its reason through', () async {
    final DataEnvelope<ObserverElevation> result =
        await elevationFor(const DataEnvelope<WeatherForecast>.failed(FailureReason.offline));
    expect(result.reason, FailureReason.offline);
  });
}
