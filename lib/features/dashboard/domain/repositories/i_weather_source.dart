import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../entities/weather_forecast.dart';

/// Uncached provider access used by the weather cache.
abstract interface class IWeatherSource {
  /// A fresh provider response, validated, or the reason it failed.
  Future<DataEnvelope<WeatherForecast>> fetchForecast(GeoLocation location);
}
