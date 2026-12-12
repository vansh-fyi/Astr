import 'dart:async';

import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/space_weather.dart';
import '../../domain/repositories/i_space_weather_source.dart';
import '../models/weather_cache_entry.dart';

/// Placeholder so the RED test compiles; replaced by the implementation in the GREEN commit.
class CachedSpaceWeatherRepository {
  CachedSpaceWeatherRepository({
    required ISpaceWeatherSource inner,
    required Box<WeatherCacheEntry> cacheBox,
    DateTime Function()? now,
  });

  static const Duration fluxRefreshInterval = Duration(hours: 24);
  static const Duration fluxMaxAge = Duration(days: 30);
  static const String fluxKey = 'flux_30_day';

  bool persistenceFailed = false;

  Stream<void> get changes => const Stream<void>.empty();

  Future<DataEnvelope<SolarFlux30Day>> getSolarFlux() async =>
      const DataEnvelope<SolarFlux30Day>.failed(FailureReason.providerUnavailable);

  Future<DataEnvelope<SolarFlux30Day>> refreshSolarFlux({bool explicit = false}) async =>
      const DataEnvelope<SolarFlux30Day>.failed(FailureReason.providerUnavailable);

  Future<void> refreshDue() async {}

  SolarFlux30Day? usableSolarFlux() => null;

  Future<void> reset() async {}

  void dispose() {}
}
