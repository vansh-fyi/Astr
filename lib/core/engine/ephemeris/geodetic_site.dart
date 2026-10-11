import 'dart:math' as math;

/// Geodetic-to-rectangular coordinates for an explicitly supplied ellipsoid.
/// Output is in the ellipsoid's body-fixed axes, in km, NOT inertial J2000.
/// Height must be ellipsoidal. Weather-grid mean-sea-level elevation cannot be
/// passed through without a verified geoid/datum conversion.
List<double> geodeticToBodyFixed({
  required double latitudeDegrees,
  required double longitudeDegrees,
  required double ellipsoidHeightMetres,
  required double equatorialRadiusKm,
  required double flattening,
}) {
  if (<double>[
        latitudeDegrees,
        longitudeDegrees,
        ellipsoidHeightMetres,
        equatorialRadiusKm,
        flattening
      ].any((double v) => !v.isFinite) ||
      latitudeDegrees.abs() > 90 ||
      longitudeDegrees.abs() > 180 ||
      equatorialRadiusKm <= 0 ||
      flattening < 0 ||
      flattening >= 1 ||
      ellipsoidHeightMetres / 1000 <= -equatorialRadiusKm * (1 - flattening)) {
    throw ArgumentError('Invalid geodetic site or reference ellipsoid');
  }
  final double lat = latitudeDegrees * math.pi / 180;
  final double lon = longitudeDegrees * math.pi / 180;
  final double e2 = flattening * (2 - flattening);
  final double n =
      equatorialRadiusKm / math.sqrt(1 - e2 * math.pow(math.sin(lat), 2));
  final double h = ellipsoidHeightMetres / 1000;
  final List<double> result = <double>[
    (n + h) * math.cos(lat) * math.cos(lon),
    (n + h) * math.cos(lat) * math.sin(lon),
    (n * (1 - e2) + h) * math.sin(lat),
  ];
  if (result.any((double v) => !v.isFinite)) {
    throw ArgumentError('Ellipsoid geometry is not numerically representable');
  }
  return result;
}
