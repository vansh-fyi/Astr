import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/space_weather.dart';
import '../../domain/repositories/i_space_weather_source.dart';
import '../datasources/noaa_space_weather_service.dart';

/// Placeholder so the RED test compiles; replaced by the implementation in the GREEN commit.
class SpaceWeatherRepositoryImpl implements ISpaceWeatherSource {
  SpaceWeatherRepositoryImpl(this._service, {DateTime Function()? now});

  // ignore: unused_field
  final NoaaSpaceWeatherService _service;

  static const String providerId = 'noaa-swpc';
  static const int schemaVersion = 1;
  static const String model = '10cm-flux-30-day';

  @override
  Future<DataEnvelope<SolarFlux30Day>> fetchSolarFlux30Day() async =>
      const DataEnvelope<SolarFlux30Day>.failed(FailureReason.providerUnavailable);
}
