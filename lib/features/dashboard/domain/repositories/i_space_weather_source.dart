import '../../../../core/data/data_envelope.dart';
import '../entities/space_weather.dart';

/// Uncached provider access used by the space-weather cache. Plan 12 adds the geomagnetic (Kp) method.
// ignore: one_member_abstracts
abstract interface class ISpaceWeatherSource {
  /// A fresh, validated 30 day 10.7 cm flux series from NOAA SWPC, or the reason it failed.
  Future<DataEnvelope<SolarFlux30Day>> fetchSolarFlux30Day();
}
