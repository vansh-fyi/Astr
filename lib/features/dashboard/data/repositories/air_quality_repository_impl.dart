import 'package:dio/dio.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../domain/entities/air_quality_forecast.dart';
import '../../domain/repositories/i_air_quality_source.dart';
import '../datasources/open_meteo_air_quality_service.dart';

/// Turns the air-quality datasource's validated map into a [DataEnvelope] with provenance and typed
/// failure reasons. The sibling of the weather source; the standard is the US AQI.
class AirQualityRepositoryImpl implements IAirQualitySource {
  /// Creates the source over [_service]; [now] is injectable for a fixed clock in tests.
  AirQualityRepositoryImpl(this._service, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final OpenMeteoAirQualityService _service;
  final DateTime Function() _now;

  /// Provenance provider id for every air-quality payload.
  static const String providerId = 'open-meteo-air-quality';

  /// Version of the parsed response shape; bump when fields change (the cache stores it).
  static const int schemaVersion = 1;

  /// The pinned model domain, recorded as the provenance model version.
  static const String model = OpenMeteoAirQualityService.domain;

  @override
  Future<DataEnvelope<AirQualityForecast>> fetchForecast(GeoLocation location) async {
    final Map<String, dynamic> data;
    try {
      data = await _service.getHourlyForecast(location);
    } on DioException catch (error) {
      return DataEnvelope<AirQualityForecast>.failed(_reason(error), message: error.message);
    } on FormatException catch (error) {
      return DataEnvelope<AirQualityForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<AirQualityForecast>.failed(FailureReason.malformedResponse);
    } on Exception catch (error) {
      return DataEnvelope<AirQualityForecast>.failed(FailureReason.providerUnavailable, message: error.toString());
    }
    try {
      final Map<String, dynamic> grid = data['grid'] as Map<String, dynamic>;
      final List<dynamic> times = data['time'] as List<dynamic>;
      final List<dynamic> aqi = data['usAqi'] as List<dynamic>;
      final List<dynamic> aod = data['aod550'] as List<dynamic>;
      // Read element by element: a plain cast would throw on null, and a null must stay null.
      final List<AirQualityHour> hours = <AirQualityHour>[
        for (int i = 0; i < times.length; i++)
          AirQualityHour(
            time: DateTime.parse(times[i] as String).toUtc(),
            usAqi: aqi[i] == null ? null : (aqi[i] as num).toInt(),
            aod550: aod[i] == null ? null : (aod[i] as num).toDouble(),
          ),
      ];
      if (hours.isEmpty) {
        return const DataEnvelope<AirQualityForecast>.failed(
          FailureReason.malformedResponse,
          message: 'No usable air-quality hours returned.',
        );
      }
      final AirQualityGrid cell = AirQualityGrid(
        latitude: (grid['latitude'] as num).toDouble(),
        longitude: (grid['longitude'] as num).toDouble(),
        elevationM: (grid['elevation'] as num?)?.toDouble(),
      );
      return DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(hours: hours, grid: cell),
        provenance: Provenance(
          provider: providerId,
          schemaVersion: schemaVersion,
          upstreamId: cell.id,
          modelVersion: model,
          fetchedAt: _now().toUtc(),
          coveredFrom: hours.first.time,
          coveredUntil: hours.last.time.add(const Duration(hours: 1)),
        ),
      );
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<AirQualityForecast>.failed(FailureReason.malformedResponse);
    } on FormatException catch (error) {
      return DataEnvelope<AirQualityForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on RangeError { // ignore: avoid_catching_errors
      return const DataEnvelope<AirQualityForecast>.failed(FailureReason.malformedResponse);
    }
  }

  /// The weather ladder: timeouts, offline, 429, 5xx, then every other bad response (including the
  /// 400 No data body) as an unsupported request that is never retried.
  static FailureReason _reason(DioException error) => switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          FailureReason.timeout,
        DioExceptionType.connectionError => FailureReason.offline,
        DioExceptionType.badResponse => switch (error.response?.statusCode) {
            429 => FailureReason.rateLimited,
            final int code when code >= 500 => FailureReason.providerUnavailable,
            _ => FailureReason.unsupportedRequest,
          },
        _ => FailureReason.providerUnavailable,
      };
}
