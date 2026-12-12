import 'dart:math' as math;

/// Astr aurora chance, eligibility part: where the aurora row exists (Phase 14.1, D-40).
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

  static double _rad(double degrees) => degrees * math.pi / 180.0;
  static double _deg(double radians) => radians * 180.0 / math.pi;

  /// The centred-dipole geomagnetic latitude in degrees of a place in geographic degrees. Not rounded.
  /// The sine is clamped to plus or minus 1 so rounding never reaches the arcsine's domain edge.
  static double dipoleLatitudeDeg(double latitude, double longitude) {
    final double p = _rad(poleLatDeg);
    final double s = math.sin(_rad(latitude)) * math.sin(p) +
        math.cos(_rad(latitude)) * math.cos(p) * math.cos(_rad(longitude - poleLonDeg));
    return _deg(math.asin(math.max(-1.0, math.min(1.0, s))));
  }

  /// Whether a geomagnetic latitude is eligible: inclusive at [eligibleMinDeg], either hemisphere.
  static bool eligibleDipoleLatitude(double phiDeg) => phiDeg.abs() >= eligibleMinDeg;

  /// Whether the aurora row exists for a place. A pure function of the place: it never reads a fetch.
  static bool eligible(double latitude, double longitude) =>
      eligibleDipoleLatitude(dipoleLatitudeDeg(latitude, longitude));
}
