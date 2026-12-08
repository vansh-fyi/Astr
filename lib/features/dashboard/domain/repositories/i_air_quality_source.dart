import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../entities/air_quality_forecast.dart';

/// Uncached provider access used by the air-quality cache. The standard is the US AQI.
// ignore: one_member_abstracts
abstract interface class IAirQualitySource {
  /// A fresh provider response, validated, or the reason it failed.
  Future<DataEnvelope<AirQualityForecast>> fetchForecast(GeoLocation location);
}
