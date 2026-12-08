import 'dart:async';

import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../domain/entities/air_quality_forecast.dart';
import '../../domain/repositories/i_air_quality_source.dart';
import '../models/weather_cache_entry.dart';

/// RED-phase skeleton: the public surface with inert behaviour, so the tests compile and fail on
/// their assertions. Replaced by the implementation in the GREEN commit.
class CachedAirQualityRepository {
  CachedAirQualityRepository({
    required IAirQualitySource inner,
    required Box<WeatherCacheEntry> cacheBox,
    required List<GeoLocation> Function() eligibleLocations,
    DateTime Function()? now,
  });

  static const Duration refreshInterval = Duration(hours: 3);
  static const Duration staleAfter = Duration(hours: 12);

  bool persistenceFailed = false;

  Stream<void> get changes => const Stream<void>.empty();
  List<GeoLocation> get eligibleLocations => const <GeoLocation>[];

  static AirQualityHour? hourAt(AirQualityForecast? forecast, DateTime instant) => null;

  DataEnvelope<AirQualityForecast>? cachedForecast(GeoLocation location) => null;

  Future<DataEnvelope<AirQualityForecast>> getForecast(GeoLocation location) async =>
      const DataEnvelope<AirQualityForecast>.failed(FailureReason.unsupportedRequest);

  Future<DataEnvelope<AirQualityForecast>> refreshForecast(GeoLocation location, {bool explicit = false}) async =>
      const DataEnvelope<AirQualityForecast>.failed(FailureReason.unsupportedRequest);

  Future<DataEnvelope<AirQualityForecast>> refreshLocation(GeoLocation location, {bool explicit = false}) =>
      refreshForecast(location, explicit: explicit);

  Future<void> refreshEligible() async {}
  Future<void> selectLocation(GeoLocation location) async {}
  Future<void> prune() async {}
  void dispose() {}
}
