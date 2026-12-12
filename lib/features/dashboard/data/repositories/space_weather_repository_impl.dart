import 'package:dio/dio.dart';

import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/space_weather.dart';
import '../../domain/repositories/i_space_weather_source.dart';
import '../datasources/noaa_space_weather_service.dart';

/// Turns the NOAA datasource's validated map into a [DataEnvelope] with provenance and typed failure
/// reasons. The sibling of the air-quality source for a global, place-independent product.
///
/// This class never decides stale versus absent (D-33): an unreachable or rejected source is a failed
/// envelope, and the cache owns what the app does about it.
class SpaceWeatherRepositoryImpl implements ISpaceWeatherSource {
  /// Creates the source over [_service]; [now] is injectable for a fixed clock in tests.
  SpaceWeatherRepositoryImpl(this._service, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final NoaaSpaceWeatherService _service;
  final DateTime Function() _now;

  /// Provenance provider id for every space-weather payload.
  static const String providerId = 'noaa-swpc';

  /// Version of the parsed response shape; bump when fields change (the cache stores it).
  static const int schemaVersion = 1;

  /// The NOAA product the payload comes from, recorded as the provenance model version.
  static const String model = '10cm-flux-30-day';

  @override
  Future<DataEnvelope<SolarFlux30Day>> fetchSolarFlux30Day() async {
    final Map<String, dynamic> data;
    try {
      data = await _service.getSolarFlux30Day();
    } on DioException catch (error) {
      return DataEnvelope<SolarFlux30Day>.failed(_reason(error), message: error.message);
    } on FormatException catch (error) {
      return DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse, message: error.message);
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse);
    } on Exception catch (error) {
      return DataEnvelope<SolarFlux30Day>.failed(FailureReason.providerUnavailable, message: error.toString());
    }
    try {
      final List<dynamic> times = data['time'] as List<dynamic>;
      final List<dynamic> flux = data['flux'] as List<dynamic>;
      if (times.length != flux.length) {
        return const DataEnvelope<SolarFlux30Day>.failed(
          FailureReason.malformedResponse,
          message: 'Flux times and values differ in length.',
        );
      }
      // The series constructor rejects too few days or a non-positive value, so a mean of a handful
      // of days or a zero can never be built from a malformed payload.
      final SolarFlux30Day series = SolarFlux30Day(<SolarFluxDay>[
        for (int i = 0; i < times.length; i++)
          SolarFluxDay(time: DateTime.parse(times[i] as String).toUtc(), sfu: (flux[i] as num).toDouble()),
      ]);
      return DataEnvelope<SolarFlux30Day>(
        availability: Availability.available,
        payload: series,
        provenance: Provenance(
          provider: providerId,
          schemaVersion: schemaVersion,
          upstreamId: SolarFlux30Day.productId,
          modelVersion: model,
          fetchedAt: _now().toUtc(),
          coveredFrom: series.days.first.time,
          coveredUntil: series.days.last.time,
        ),
      );
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse);
    } on FormatException catch (error) {
      return DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse, message: error.message);
    } on RangeError { // ignore: avoid_catching_errors
      return const DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse);
    } on ArgumentError { // ignore: avoid_catching_errors
      return const DataEnvelope<SolarFlux30Day>.failed(FailureReason.malformedResponse);
    }
  }

  /// The NOAA product the Kp payload comes from, recorded as the provenance model version.
  static const String kpModel = 'noaa-planetary-k-index-forecast';

  @override
  Future<DataEnvelope<KpForecast>> fetchKpForecast() async {
    final Map<String, dynamic> data;
    try {
      data = await _service.getKpForecast();
    } on DioException catch (error) {
      return DataEnvelope<KpForecast>.failed(_reason(error), message: error.message);
    } on NoaaSpaceWeatherStatusException catch (error) {
      // Must precede FormatException, which it extends: a status answer is a provider answer, not
      // a malformed body.
      return DataEnvelope<KpForecast>.failed(_statusReason(error.statusCode), message: error.message);
    } on FormatException catch (error) {
      return DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse);
    } on Exception catch (error) {
      return DataEnvelope<KpForecast>.failed(FailureReason.providerUnavailable, message: error.toString());
    }
    try {
      final List<dynamic> times = data['time'] as List<dynamic>;
      final List<dynamic> kp = data['kp'] as List<dynamic>;
      final List<dynamic> status = data['status'] as List<dynamic>;
      if (times.length != kp.length || times.length != status.length) {
        return const DataEnvelope<KpForecast>.failed(
          FailureReason.malformedResponse,
          message: 'Kp times, values and statuses differ in length.',
        );
      }
      // The forecast constructor rejects an empty, unaligned, out-of-range or noncontiguous run, so a
      // forecast can never be built from a payload the datasource would not have accepted.
      final KpForecast forecast = KpForecast(<KpBin>[
        for (int i = 0; i < times.length; i++)
          KpBin(
            start: DateTime.parse(times[i] as String).toUtc(),
            kp: (kp[i] as num).toDouble(),
            status: KpStatus.values.byName(status[i] as String),
          ),
      ]);
      return DataEnvelope<KpForecast>(
        availability: Availability.available,
        payload: forecast,
        provenance: Provenance(
          provider: providerId,
          schemaVersion: schemaVersion,
          upstreamId: KpForecast.productId,
          modelVersion: kpModel,
          fetchedAt: _now().toUtc(),
          coveredFrom: forecast.coveredFrom,
          coveredUntil: forecast.coveredUntil,
        ),
      );
    } on TypeError { // ignore: avoid_catching_errors
      return const DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse);
    } on FormatException catch (error) {
      return DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on ArgumentError { // ignore: avoid_catching_errors
      // An unknown status name from the enum lookup, or a RangeError from a short list.
      return const DataEnvelope<KpForecast>.failed(FailureReason.malformedResponse);
    }
  }

  /// The same status ladder as [_reason]: 429, 5xx, then every other answer as unsupported.
  static FailureReason _statusReason(int? code) => switch (code) {
        429 => FailureReason.rateLimited,
        final int c when c >= 500 => FailureReason.providerUnavailable,
        _ => FailureReason.unsupportedRequest,
      };

  /// The weather ladder: timeouts, offline, 429, 5xx, then every other bad response as an
  /// unsupported request that is never retried.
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
