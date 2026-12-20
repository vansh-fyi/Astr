import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../features/dashboard/data/models/weather_cache_entry.dart';
import '../features/data_layer/models/zone_cache_entry.dart';
import '../features/profile/domain/entities/saved_location.dart';
// Conditional import for path_provider (only on mobile platforms)
import 'hive_init_mobile.dart' if (dart.library.html) 'hive_init_web.dart';

const String _spaceWeatherBoxName = 'spaceWeatherCache';
const String _catalogueRecentsLedgerBoxName = 'catalogueRecentsLedger';
const String _catalogueRecentPayloadBoxName = 'catalogueRecentPayloads';
const String _catalogueIdentityNotesBoxName = 'catalogueIdentityNotes';
const String _catalogueCalculationBoxName = 'catalogueOwnedCalculations';
const String _orbitProviderPolicyBoxName = 'orbitProviderPolicy';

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

  await openCatalogueOwnedBoxes();
  await openOrbitProviderPolicyBox();
}

/// Opens the record of orbit provider stops and request times.
///
/// It sits outside the Recents rules, because a provider's limits outlive the
/// eviction of an object. Without it no CelesTrak request is made. [path] keeps
/// it apart from the other boxes.
Future<void> openOrbitProviderPolicyBox({String? path}) async {
  try {
    await Hive.openBox<String>(_orbitProviderPolicyBoxName, path: path);
  } on Object catch (error) {
    debugPrint('[OrbitProviders] policy record could not open: $error');
  }
}

/// The orbit provider policy record, or null when it could not be opened.
Box<String>? get orbitProviderPolicyBox =>
    _optionalStringBox(_orbitProviderPolicyBoxName);

/// Opens the Recents ledger, payload, identity note and calculation boxes.
///
/// Recents are disposable: without these boxes every object still opens, and
/// the catalogue only forgets what was opened, so a failure is logged and not
/// thrown. Tests call this after `Hive.init` on a temporary directory.
Future<void> openCatalogueOwnedBoxes() async {
  try {
    await Hive.openBox<String>(_catalogueRecentsLedgerBoxName);
    await Hive.openBox<String>(_catalogueRecentPayloadBoxName);
    await Hive.openBox<String>(_catalogueIdentityNotesBoxName);
    // Last, so that a box that cannot open never keeps the ones above closed.
    await Hive.openBox<String>(_catalogueCalculationBoxName);
  } on Object catch (error) {
    debugPrint('[CatalogueRecents] owned cache could not open: $error');
  }
}

/// The single-record Recents ledger, or null when it could not be opened.
Box<String>? get catalogueRecentsLedgerBox =>
    _optionalStringBox(_catalogueRecentsLedgerBoxName);

/// Disposable per-object payloads keyed by object and generation, or null.
Box<String>? get catalogueRecentPayloadBox =>
    _optionalStringBox(_catalogueRecentPayloadBoxName);

/// Disposable retained calculations keyed by object and generation, or null.
Box<String>? get catalogueOwnedCalculationBox =>
    _optionalStringBox(_catalogueCalculationBoxName);

/// Per-device identity notes that outlive eviction, or null when unavailable.
Box<String>? get catalogueIdentityNotesBox =>
    _optionalStringBox(_catalogueIdentityNotesBoxName);

Box<String>? _optionalStringBox(String name) {
  if (!Hive.isBoxOpen(name)) return null;
  try {
    return Hive.box<String>(name);
    // Hive reports an open box with the wrong type as a HiveError.
    // ignore: avoid_catching_errors
  } on HiveError {
    return null;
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
