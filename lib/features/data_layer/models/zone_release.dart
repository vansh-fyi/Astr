import 'package:flutter/foundation.dart';

/// Identity carried by a zone from the versioned release endpoint.
///
/// See `docs/data/zones/schema-2-contract.json` for supported models.
@immutable
class ZoneRelease {
  const ZoneRelease({
    required this.id,
    required this.schemaVersion,
    required this.modelVersion,
  });

  final String id;
  final int schemaVersion;
  final String modelVersion;

  static const String legacyThresholds = 'astr-zone-legacy-thresholds-2';
  static const String legacyLadder = 'astr-zone-legacy-ladder-1';
  static const String calibrated = 'astr-zone-calibrated-1';
  static const String calibratedTen = 'astr-zone-calibrated-10-1';

  static const Set<String> supportedModels = <String>{
    legacyThresholds,
    legacyLadder,
    calibrated,
    calibratedTen,
  };

  int get maxZone => modelVersion == calibratedTen ? 10 : 9;

  @override
  bool operator ==(Object other) =>
      other is ZoneRelease &&
      other.id == id &&
      other.schemaVersion == schemaVersion &&
      other.modelVersion == modelVersion;

  @override
  int get hashCode => Object.hash(id, schemaVersion, modelVersion);

  @override
  String toString() => 'ZoneRelease($id, $schemaVersion, $modelVersion)';
}
