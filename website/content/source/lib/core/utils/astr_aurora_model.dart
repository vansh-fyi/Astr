import 'dart:math' as math;

/// Astr aurora eligibility, chance and viewing notes (Phase 14.1).
///
/// Spec: docs/astr_aurora_chance.md. Reference: scripts/astr_aurora.py. Test vectors:
/// test/fixtures/astr_aurora.vectors.json. The TypeScript port is website/src/lib/astr-aurora.ts.
///
/// The row exists if and only if the absolute centred-dipole geomagnetic latitude of the selected place is at
/// least [eligibleMinDeg]. That is a pure function of latitude and longitude: no fetch, date, hour or forecast
/// takes part, and the latitude is never rounded. This file deliberately does not import the sky model (D-34):
/// aurora never reaches the verdict or the best window.
abstract final class AstrAuroraModel {
  /// IGRF-14 degree 1 Gauss coefficient g10 in nT, epoch 2025.0.
  static const double g10 = -29350;

  /// IGRF-14 degree 1 Gauss coefficient g11 in nT, epoch 2025.0.
  static const double g11 = -1410.3;

  /// IGRF-14 degree 1 Gauss coefficient h11 in nT, epoch 2025.0.
  static const double h11 = 4545.5;

  /// The dipole moment term in nT, derived from [g10], [g11] and [h11] (29733.365).
  static final double b0 = math.sqrt(g10 * g10 + g11 * g11 + h11 * h11);

  /// The geomagnetic north pole's latitude in degrees north, derived (80.789).
  static final double poleLatDeg = _deg(math.asin(-g10 / b0));

  /// The geomagnetic north pole's longitude in degrees east, derived (287.237).
  static final double poleLonDeg = _deg(math.atan2(h11, g11)) + 180.0;

  /// The smallest absolute geomagnetic latitude at which the row exists, inclusive. Proposal: NOAA's G4 level,
  /// "typically 45 deg geomagnetic lat.", 60 days per cycle (docs/astr_aurora_chance.md, section 2.1).
  static const double eligibleMinDeg = 45;

  // Kp thresholds from docs/data/aurora/kp-latitude-reference.json.
  static const double _kpNeedMinDeg = 40;
  static const double _kpNeedNoaaMaxDeg = 55;
  static const double _kpNeedNoaaInterceptDeg = 85;
  static const double _kpNeedSlopeDeg = 5;
  // Carbary (2005), Table 1, magnetic midnight, equatorward fit.
  static const double _kpNeedRampZeroLatDeg = 67.22;
  static const double _kpNeedRampDegPerKp = 1.89;
  static const double _kpNeedRampCap = 6;
  static const double _kpNeedZeroDeg = 66; // Astr quiet-zone proposal.

  // Unverified proposals for the chance bands and viewing notes.
  static const double _levelLikelyMin = 2;
  static const double _levelPossibleMin = 0;
  static const double _levelUnlikelyMin = -1;
  static const double _blockerDaylightSunAltitudeDeg = -12;
  static const double _blockerCloudMaxFraction = 0.70;
  static const double _blockerMoonMinAltitudeDeg = 0;
  static const double _blockerMoonMinIllumination = 0.5;
  static const int _blockerZoneMin = 7;

  static const int _kpBinSeconds = 10800;

  static double _rad(double degrees) => degrees * (math.pi / 180.0);
  static double _deg(double radians) => radians * 180.0 / math.pi;

  /// The centred-dipole geomagnetic latitude in degrees, or NaN for invalid coordinates.
  /// The sine is clamped to plus or minus 1 so rounding never reaches the arcsine's domain edge.
  static double dipoleLatitudeDeg(double latitude, double longitude) {
    if (!(latitude.abs() <= 90) || !longitude.isFinite) return double.nan;
    final double p = _rad(poleLatDeg);
    final double s = math.sin(_rad(latitude)) * math.sin(p) +
        math.cos(_rad(latitude)) *
            math.cos(p) *
            math.cos(_rad(longitude - poleLonDeg));
    return _deg(math.asin(math.max(-1.0, math.min(1.0, s))));
  }

  /// Whether a geomagnetic latitude is eligible: inclusive at [eligibleMinDeg], either hemisphere.
  static bool eligibleDipoleLatitude(double phiDeg) =>
      phiDeg.abs() >= eligibleMinDeg;

  /// Whether the aurora row exists for a place. A pure function of the place: it never reads a fetch.
  static bool eligible(double latitude, double longitude) =>
      eligibleDipoleLatitude(dipoleLatitudeDeg(latitude, longitude));

  /// The Kp threshold for absolute dipole latitude in degrees.
  static double? kNeed(double phi) {
    final double latitude = phi.abs();
    if (!latitude.isFinite || latitude < _kpNeedMinDeg) return null;
    if (latitude <= _kpNeedNoaaMaxDeg) {
      return (_kpNeedNoaaInterceptDeg - latitude) / _kpNeedSlopeDeg;
    }
    if (latitude < _kpNeedZeroDeg) {
      return math.min(
        _kpNeedRampCap,
        (_kpNeedRampZeroLatDeg - latitude) / _kpNeedRampDegPerKp,
      );
    }
    return 0;
  }

  static AuroraLevel _levelForMargin(double margin) {
    if (margin >= _levelLikelyMin) return AuroraLevel.likely;
    if (margin >= _levelPossibleMin) return AuroraLevel.possible;
    if (margin >= _levelUnlikelyMin) return AuroraLevel.unlikely;
    return AuroraLevel.veryUnlikely;
  }

  /// The proposed chance word from Kp in thirds and dipole latitude.
  static AuroraLevel? chanceLevel(double kp, double phi) {
    final double? threshold = kNeed(phi);
    if (threshold == null || !(kp >= 0 && kp <= 9)) return null;
    return _levelForMargin(kp - threshold);
  }

  /// The first applicable viewing note. Unusable inputs contribute no note.
  static AuroraBlocker blocker({
    double? sunAltitudeDeg,
    double? cloudFraction,
    double? moonAltitudeDeg,
    double? moonIllumination,
    num? zone,
  }) {
    if (sunAltitudeDeg != null &&
        sunAltitudeDeg > _blockerDaylightSunAltitudeDeg &&
        sunAltitudeDeg <= 90) {
      return AuroraBlocker.daylight;
    }
    if (cloudFraction != null &&
        cloudFraction > _blockerCloudMaxFraction &&
        cloudFraction <= 1) {
      return AuroraBlocker.cloud;
    }
    if (moonAltitudeDeg != null &&
        moonAltitudeDeg > _blockerMoonMinAltitudeDeg &&
        moonAltitudeDeg <= 90 &&
        moonIllumination != null &&
        moonIllumination >= _blockerMoonMinIllumination &&
        moonIllumination <= 1) {
      return AuroraBlocker.moon;
    }
    if (zone != null && zone >= _blockerZoneMin && zone <= 9 && zone % 1 == 0) {
      return AuroraBlocker.zone;
    }
    return AuroraBlocker.none;
  }

  /// Assess an eligible place using one Kp bin and optional viewing conditions.
  static AuroraAssessment? assess(
    double kp,
    double latitude,
    double longitude, {
    double? sunAltitudeDeg,
    double? cloudFraction,
    double? moonAltitudeDeg,
    double? moonIllumination,
    num? zone,
  }) {
    if (!(kp >= 0 && kp <= 9)) return null;
    final double phi = dipoleLatitudeDeg(latitude, longitude);
    if (!eligibleDipoleLatitude(phi)) return null;
    final double threshold = kNeed(phi)!;
    return AuroraAssessment(
      level: _levelForMargin(kp - threshold),
      blocker: blocker(
        sunAltitudeDeg: sunAltitudeDeg,
        cloudFraction: cloudFraction,
        moonAltitudeDeg: moonAltitudeDeg,
        moonIllumination: moonIllumination,
        zone: zone,
      ),
      kNeed: threshold,
      dipoleLatitude: phi,
    );
  }

  /// Start of the containing three-hour UTC bin, in Unix seconds.
  static int kpBinStartEpoch(num epochSeconds) =>
      (epochSeconds / _kpBinSeconds).floor() * _kpBinSeconds;

  /// Round half up for display. Pass the original Kp to the chance calculation.
  static int kpDisplay(double kp) => (kp + 0.5).floor();
}

enum AuroraLevel { likely, possible, unlikely, veryUnlikely }

enum AuroraBlocker { none, daylight, cloud, moon, zone }

/// The chance from Kp and place, with a separate note on viewing conditions.
final class AuroraAssessment {
  const AuroraAssessment({
    required this.level,
    required this.blocker,
    required this.kNeed,
    required this.dipoleLatitude,
  });

  final AuroraLevel level;
  final AuroraBlocker blocker;
  final double kNeed;
  final double dipoleLatitude;
}
