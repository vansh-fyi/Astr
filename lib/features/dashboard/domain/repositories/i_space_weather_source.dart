import '../../../../core/data/data_envelope.dart';
import '../entities/space_weather.dart';

/// Uncached provider access used by the space-weather cache: one method per NOAA product.
abstract interface class ISpaceWeatherSource {
  /// A fresh, validated 30 day 10.7 cm flux series from NOAA SWPC, or the reason it failed.
  Future<DataEnvelope<SolarFlux30Day>> fetchSolarFlux30Day();

  /// A fresh, validated planetary Kp forecast from NOAA SWPC, or the reason it failed.
  Future<DataEnvelope<KpForecast>> fetchKpForecast();
}
