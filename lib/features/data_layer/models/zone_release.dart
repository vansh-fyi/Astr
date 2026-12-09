import 'package:flutter/foundation.dart';

import '../../../core/utils/astr_zone_scale.dart';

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

  bool get hasStoredRatio => modelVersion != legacyThresholds;

  double get implicitUpperBound => modelVersion == calibratedTen ? 0.08 : 0.32;

  int get maxZone => modelVersion == calibratedTen ? 10 : 9;

  List<double> get edges => modelVersion == calibratedTen
      ? <double>[0.08, ...AstrZoneScale.edges]
      : AstrZoneScale.edges;

  int zoneForSerializedRatio(double r) {
    final Float32List stored = Float32List.fromList(<double>[r, ...edges]);
    return 1 +
        stored.skip(1).takeWhile((double edge) => stored[0] >= edge).length;
  }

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
