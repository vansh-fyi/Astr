import 'dart:math' as math;

/// SPICE reception stellar aberration, in one shared inertial frame.
/// Position may already include light time; velocity is the observer's
/// reception velocity relative to the solar-system barycentre, in km/s.
/// This Newtonian correction excludes gravitational deflection and refraction.
/// Model: https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/stelab_c.html
List<double> stellarAberration({
  required List<double> positionKm,
  required List<double> observerBarycentricVelocityKmPerSecond,
}) {
  final List<double> velocity = observerBarycentricVelocityKmPerSecond;
  if (positionKm.length != 3 || velocity.length != 3 ||
      !positionKm.every((double v) => v.isFinite) ||
      !velocity.every((double v) => v.isFinite)) {
    throw ArgumentError('Expected finite three-component vectors');
  }
  const double c = 299792.458;
  final List<double> beta = velocity.map((double v) => v / c).toList();
  final double speedSquared = beta.fold<double>(0, (double s, double v) => s + v * v);
  if (speedSquared >= 1) {
    throw ArgumentError('Observer speed must be less than light speed');
  }
  // Scaling avoids overflow/underflow while normalizing finite positions.
  final double scale = positionKm.fold<double>(0, (double s, double v) => math.max(s, v.abs()));
  if (scale == 0) return List<double>.unmodifiable(positionKm);
  final List<double> scaled = positionKm.map((double v) => v / scale).toList();
  final double length = math.sqrt(scaled.fold<double>(0, (double s, double v) => s + v * v));
  final List<double> direction = scaled.map((double v) => v / length).toList();
  double radial = 0;
  for (int i = 0; i < 3; i++) {
    radial += direction[i] * beta[i];
  }
  final List<double> transverse = List<double>.generate(3, (int i) => beta[i] - radial * direction[i]);
  final double sinSquared = transverse.fold<double>(0, (double s, double v) => s + v * v);
  final double cosine = math.sqrt(math.max(0, 1 - sinSquared));
  final List<double> result = List<double>.generate(3,
      (int i) => (scaled[i] * cosine + length * transverse[i]) * scale);
  if (!result.every((double v) => v.isFinite)) {
    throw ArgumentError('Corrected position exceeds finite numeric range');
  }
  return List<double>.unmodifiable(result);
}
