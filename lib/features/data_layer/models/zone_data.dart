import 'package:flutter/foundation.dart';

import 'zone_release.dart';

/// A stored zone measurement or a confirmed implicit Zone 1.
@immutable
class ZoneData {
  const ZoneData({
    required this.astrZone,
    required this.radiance,
    required this.sqm,
    this.isStale = false,
    this.fetchedAt,
    this.persistenceFailed = false,
    this.release,
    this.r,
    this.implicit = false,
    this.rUpperBound,
  });

  final int astrZone;

  /// Radiance in nW/cm²/sr. Implicit cells may omit it.
  final double? radiance;

  /// Modelled total zenith brightness, in mag/arcsec².
  final double? sqm;
  final bool isStale;
  final DateTime? fetchedAt;
  final bool persistenceFailed;
  final ZoneRelease? release;

  /// Artificial-to-natural zenith brightness when supplied by the release.
  final double? r;

  final bool implicit;

  /// Exclusive ratio bound for a confirmed omitted cell in a versioned release.
  final double? rUpperBound;

  bool get isValid {
    if (astrZone < 1 || astrZone > (release?.maxZone ?? 9)) return false;
    final double? value = r;
    if (value != null && (!value.isFinite || value < 0)) return false;
    if (implicit) return astrZone == 1;
    final double? rad = radiance;
    final double? brightness = sqm;
    return rad != null &&
        rad.isFinite &&
        rad >= 0 &&
        brightness != null &&
        brightness.isFinite &&
        brightness > 0;
  }

  ZoneData copyWith({
    int? astrZone,
    double? radiance,
    double? sqm,
    bool? isStale,
    DateTime? fetchedAt,
    bool? persistenceFailed,
    ZoneRelease? release,
    double? r,
    bool? implicit,
    double? rUpperBound,
  }) {
    return ZoneData(
      astrZone: astrZone ?? this.astrZone,
      radiance: radiance ?? this.radiance,
      sqm: sqm ?? this.sqm,
      isStale: isStale ?? this.isStale,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      persistenceFailed: persistenceFailed ?? this.persistenceFailed,
      release: release ?? this.release,
      r: r ?? this.r,
      implicit: implicit ?? this.implicit,
      rUpperBound: rUpperBound ?? this.rUpperBound,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZoneData &&
          other.astrZone == astrZone &&
          other.radiance == radiance &&
          other.sqm == sqm &&
          other.release == release &&
          other.r == r &&
          other.implicit == implicit &&
          other.rUpperBound == rUpperBound;

  @override
  int get hashCode =>
      Object.hash(astrZone, radiance, sqm, release, r, implicit, rUpperBound);

  @override
  String toString() =>
      'ZoneData(astrZone: $astrZone, radiance: $radiance, sqm: $sqm, '
      'release: $release, r: $r, implicit: $implicit, bound: $rUpperBound)';
}
