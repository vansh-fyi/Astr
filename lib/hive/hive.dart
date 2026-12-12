import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../features/dashboard/data/models/weather_cache_entry.dart';
import '../features/data_layer/models/zone_cache_entry.dart';
import '../features/profile/domain/entities/saved_location.dart';
// Conditional import for path_provider (only on mobile platforms)
import 'hive_init_mobile.dart' if (dart.library.html) 'hive_init_web.dart';

const String _spaceWeatherBoxName = 'spaceWeatherCache';

Future<void> initHive() async {
  // Platform-specific initialization
  await initializeHivePlatform();

  // Open boxes
  await Hive.openBox<String>('prefs');
  await Hive.openBox('settings');
  await Hive.openBox<SavedLocation>('locations');
  await Hive.openBox<WeatherCacheEntry>('weatherCache');
  await Hive.openBox<WeatherCacheEntry>('airQualityCache');
  await Hive.openBox<ZoneCacheEntry>('zoneCache');

  try {
    await Hive.openBox<WeatherCacheEntry>(_spaceWeatherBoxName);
  } on Object catch (error) {
    debugPrint('[SpaceWeatherCache] optional cache could not open: $error');
  }
}

/// Optional storage can be absent without preventing providers from resolving.
Box<WeatherCacheEntry>? get spaceWeatherCacheBox {
  if (!Hive.isBoxOpen(_spaceWeatherBoxName)) return null;
  try {
    return Hive.box<WeatherCacheEntry>(_spaceWeatherBoxName);
    // Hive reports an open box with the wrong type as a HiveError.
    // ignore: avoid_catching_errors
  } on HiveError {
    return null;
  }
}
