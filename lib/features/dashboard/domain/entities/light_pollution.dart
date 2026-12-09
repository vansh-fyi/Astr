import 'package:equatable/equatable.dart';

import '../../../data_layer/models/zone_release.dart';

enum LightPollutionSource {
  precise,
  fallback,
  estimated,
}

class LightPollution extends Equatable {
  const LightPollution({
    required this.visibilityIndex,
    required this.artificialRatio,
    required this.mpsas,
    required this.source,
    required this.zone,
    this.radiance,
    this.zoneRelease,
    this.implicit = false,
    this.rUpperBound,
    this.isStale = false,
    this.lastUpdated,
  });

  factory LightPollution.unknown() => const LightPollution(
        visibilityIndex: 0,
        artificialRatio: double.nan,
        mpsas: double.nan,
        source: LightPollutionSource.estimated,
        zone: 'unavailable',
      );

  final int visibilityIndex;

  /// Satellite radiance in nW/cm²/sr, when supplied by the release.
  final double? radiance;

  /// Artificial-to-natural zenith ratio used by the sky verdict.
  final double artificialRatio;
  final double mpsas;
  final LightPollutionSource source;
  final String zone;
  final ZoneRelease? zoneRelease;
  final bool implicit;
  final double? rUpperBound;
  final bool isStale;
  final DateTime? lastUpdated;

  bool get isAvailable =>
      visibilityIndex >= 1 &&
      visibilityIndex <= (zoneRelease?.maxZone ?? 9) &&
      artificialRatio.isFinite &&
      artificialRatio >= 0 &&
      mpsas.isFinite;

  @override
  List<Object?> get props => <Object?>[
        visibilityIndex, radiance, artificialRatio, mpsas, source, zone,
        zoneRelease, implicit, rUpperBound, isStale, lastUpdated,
      ];
}
