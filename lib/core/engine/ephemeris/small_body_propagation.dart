/// Two-body motion about the Sun from perihelion elements, for every conic
/// (docs/small-body-qualification.md). It carries no planetary perturbation or
/// non-gravitational force, so the caller bounds the interval it is used over.
library;

import 'dart:math' as math;

/// GM of the Sun in km^3/s^2 (JPL DE440).
const double sunGmKm3PerSecond2 = 132712440041.27942;

/// Kilometres in one astronomical unit (IAU 2012).
const double kilometresPerAu = 149597870.7;

/// Mean obliquity of J2000 as JPL states its ecliptic elements (84381.448").
const double _obliquityRadians = 84381.448 / 3600 * math.pi / 180;

/// Heliocentric state in the ICRF equatorial frame.
typedef SmallBodyState = ({List<double> positionKm, List<double> velocityKmPerSecond});

/// A conic fixed by its perihelion, propagated with universal variables.
class SmallBodyPropagator {
  /// Elements are heliocentric, in the ecliptic and equinox of J2000.
  /// [perihelionTdbSeconds] counts TDB seconds from J2000.
  ///
  /// Throws an [ArgumentError] for a non-finite value, a perihelion distance
  /// that is not positive or a negative eccentricity.
  factory SmallBodyPropagator({
    required double perihelionDistanceAu,
    required double eccentricity,
    required double inclinationDegrees,
    required double ascendingNodeDegrees,
    required double argumentOfPerihelionDegrees,
    required double perihelionTdbSeconds,
    double gmKm3PerSecond2 = sunGmKm3PerSecond2,
  }) {
    final List<double> values = <double>[
      perihelionDistanceAu,
      eccentricity,
      inclinationDegrees,
      ascendingNodeDegrees,
      argumentOfPerihelionDegrees,
      perihelionTdbSeconds,
      gmKm3PerSecond2,
    ];
    if (values.any((double v) => !v.isFinite) ||
        perihelionDistanceAu <= 0 ||
        eccentricity < 0 ||
        gmKm3PerSecond2 <= 0) {
      throw ArgumentError('Invalid conic elements');
    }
    final double i = inclinationDegrees * math.pi / 180;
    final double node = ascendingNodeDegrees * math.pi / 180;
    final double argp = argumentOfPerihelionDegrees * math.pi / 180;
    final double cn = math.cos(node);
    final double sn = math.sin(node);
    final double cw = math.cos(argp);
    final double sw = math.sin(argp);
    final double ci = math.cos(i);
    final double si = math.sin(i);
    final double q = perihelionDistanceAu * kilometresPerAu;
    final double speed = math.sqrt(gmKm3PerSecond2 * (1 + eccentricity) / q);
    final List<double> toPerihelion = _equatorial(<double>[cn * cw - sn * sw * ci, sn * cw + cn * sw * ci, sw * si]);
    final List<double> alongMotion = _equatorial(<double>[-cn * sw - sn * cw * ci, -sn * sw + cn * cw * ci, cw * si]);
    return SmallBodyPropagator._(
      q,
      eccentricity,
      perihelionTdbSeconds,
      gmKm3PerSecond2,
      <double>[for (final double v in toPerihelion) v * q],
      <double>[for (final double v in alongMotion) v * speed],
    );
  }

  SmallBodyPropagator._(this._q, this._e, this._tp, this._gm, this._r0, this._v0);

  final double _q;
  final double _e;
  final double _tp;
  final double _gm;
  final List<double> _r0;
  final List<double> _v0;

  static const int _maxIterations = 200;

  /// Position and velocity at [tdbSeconds] from J2000.
  ///
  /// Throws a [StateError] when the bounded solver does not converge.
  SmallBodyState stateAt(double tdbSeconds) {
    double dt = tdbSeconds - _tp;
    // 1/a, zero for a parabola and negative for a hyperbola.
    final double alpha = (1 - _e) / _q;
    if (alpha > 0) {
      final double period = 2 * math.pi / (math.sqrt(_gm) * math.pow(alpha, 1.5));
      dt -= period * (dt / period).roundToDouble();
    }
    final double chi = _solve(alpha, math.sqrt(_gm) * dt);
    final double z = alpha * chi * chi;
    final (double c, double s) = _stumpff(z);
    final double f = 1 - chi * chi * c / _q;
    final double g = dt - chi * chi * chi * s / math.sqrt(_gm);
    final List<double> r = List<double>.generate(3, (int k) => f * _r0[k] + g * _v0[k]);
    final double radius = math.sqrt(r[0] * r[0] + r[1] * r[1] + r[2] * r[2]);
    final double fDot = math.sqrt(_gm) / (radius * _q) * chi * (z * s - 1);
    final double gDot = 1 - chi * chi * c / radius;
    final List<double> v = List<double>.generate(3, (int k) => fDot * _r0[k] + gDot * _v0[k]);
    if (r.any((double x) => !x.isFinite) || v.any((double x) => !x.isFinite)) {
      throw StateError('Two-body state is not finite');
    }
    return (positionKm: r, velocityKmPerSecond: v);
  }

  /// Solves the universal Kepler equation from perihelion,
  /// e chi^3 S + q chi = sqrt(GM) dt. Its derivative is the radius, never
  /// below q, so the root is bracketed: Newton steps that leave the bracket
  /// are replaced by bisection.
  double _solve(double alpha, double target) {
    if (target == 0) return 0;
    final double bound = _rootBound(alpha, target.abs());
    double low = target > 0 ? 0 : -bound;
    double high = target > 0 ? bound : 0;
    double chi = (low + high) / 2;
    for (int iteration = 0; iteration < _maxIterations; iteration++) {
      final (double c, double s) = _stumpff(alpha * chi * chi);
      final double value = _e * chi * chi * chi * s + _q * chi - target;
      if (value == 0) return chi;
      // An overflowed hyperbolic term is beyond the root on that side.
      if (value.isNaN ? chi > 0 : value > 0) {
        high = chi;
      } else {
        low = chi;
      }
      double next = chi - value / (_e * chi * chi * c + _q);
      if (!next.isFinite || next <= low || next >= high) next = (low + high) / 2;
      if ((next - chi).abs() <= 1e-14 * next.abs()) return next;
      chi = next;
    }
    throw StateError('Universal Kepler equation did not converge');
  }

  /// The smallest of the bounds on |chi| that hold for this conic. A loose
  /// bracket on a hyperbola leaves Newton creeping down an exponential.
  double _rootBound(double alpha, double target) {
    double bound = target / _q;
    if (alpha > 0) {
      // Half a period at most, after the reduction: eccentric anomaly pi.
      bound = math.min(bound, math.pi / math.sqrt(alpha));
    } else {
      // S is at least 1/6 when z is not positive, and e is at least 1.
      bound = math.min(bound, math.pow(6 * target / _e, 1 / 3).toDouble());
      if (alpha < 0) {
        // e sinh H - H = N gives sinh H <= N / (e - 1).
        final double k = math.sqrt(-alpha);
        final double x = target * k * k * k / (_e - 1);
        bound = math.min(bound, math.log(x + math.sqrt(x * x + 1)) / k);
      }
    }
    // Rounding must not leave the root just outside.
    return bound * (1 + 1e-9);
  }

  /// Stumpff functions C and S, by series near zero where the closed forms
  /// lose their digits.
  static (double, double) _stumpff(double z) {
    if (z.abs() < 1) {
      double c = 0;
      double s = 0;
      double term = 1;
      for (int k = 0; k < 12; k++) {
        // term is (-z)^k / (2k)!
        c += term / ((2 * k + 1) * (2 * k + 2));
        s += term / ((2 * k + 1) * (2 * k + 2) * (2 * k + 3));
        term *= -z / ((2 * k + 1) * (2 * k + 2));
      }
      return (c, s);
    }
    final double y = math.sqrt(z.abs());
    if (z > 0) return ((1 - math.cos(y)) / z, (y - math.sin(y)) / (y * y * y));
    final double up = math.exp(y);
    final double down = math.exp(-y);
    return (((up + down) / 2 - 1) / -z, ((up - down) / 2 - y) / (y * y * y));
  }

  static List<double> _equatorial(List<double> ecliptic) {
    final double c = math.cos(_obliquityRadians);
    final double s = math.sin(_obliquityRadians);
    return <double>[ecliptic[0], c * ecliptic[1] - s * ecliptic[2], s * ecliptic[1] + c * ecliptic[2]];
  }
}
