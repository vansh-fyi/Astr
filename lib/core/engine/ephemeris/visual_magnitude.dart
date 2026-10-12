// Visual magnitudes for ranking bright bodies, ported from Astronomy Engine
// 2.1.19 (MIT licence, Copyright (c) 2019-2023 Don Cross; notice in NOTICE).
// Sources it cites: Hilton (2005, AJ 129, 2902) for Mercury and Venus; the
// classic Explanatory Supplement fits for Mars, Jupiter, Uranus, Neptune and
// Pluto; Schlyter's formula with ring tilt for Saturn; a phase-curve fit for
// the Moon. Ranking grade (about 0.1 mag), not photometric science.
import 'dart:math' as math;

const double kmPerAu = 149597870.7;
const double _auPerParsec = 206264.80624709636;

/// Apparent visual magnitude of a NAIF [target] (10 Sun, 301 Moon, 199
/// Mercury, 299 Venus, 4-9 Mars to Pluto systems) from its phase angle
/// (degrees, Sun-body-observer), distance to the Sun and to the observer (AU).
/// Saturn needs [saturnRingTiltDegrees]; other bodies ignore it.
double visualMagnitude({
  required int target,
  required double phaseDegrees,
  required double heliocentricAu,
  required double geocentricAu,
  double? saturnRingTiltDegrees,
}) {
  if (!<double>[phaseDegrees, heliocentricAu, geocentricAu].every((double v) => v.isFinite) ||
      geocentricAu <= 0 ||
      (target != 10 && heliocentricAu <= 0)) {
    throw ArgumentError('Invalid magnitude geometry');
  }
  switch (target) {
    case 10:
      return -0.17 + 5 * _log10(geocentricAu / _auPerParsec);
    case 301:
      final double rad = phaseDegrees * math.pi / 180;
      const double moonMeanDistanceAu = 385000.6 / kmPerAu;
      return -12.717 + 1.49 * rad.abs() + 0.0431 * math.pow(rad, 4) +
          5 * _log10(heliocentricAu * geocentricAu / moonMeanDistanceAu);
    case 6:
      final double? tilt = saturnRingTiltDegrees;
      if (tilt == null || !tilt.isFinite) throw ArgumentError('Saturn needs its ring tilt');
      final double s = math.sin((tilt * math.pi / 180).abs());
      return -9.0 + 0.044 * phaseDegrees + s * (-2.6 + 1.2 * s) + 5 * _log10(heliocentricAu * geocentricAu);
  }
  final (double c0, double c1, double c2, double c3) = switch (target) {
    199 => (-0.60, 4.98, -4.88, 3.02),
    299 => phaseDegrees < 163.6 ? (-4.47, 1.03, 0.57, 0.13) : (0.98, -1.02, 0.0, 0.0),
    4 => (-1.52, 1.60, 0.0, 0.0),
    5 => (-9.40, 0.50, 0.0, 0.0),
    7 => (-7.19, 0.25, 0.0, 0.0),
    8 => (-6.87, 0.0, 0.0, 0.0),
    9 => (-1.00, 4.00, 0.0, 0.0),
    _ => throw ArgumentError.value(target, 'target', 'No magnitude model'),
  };
  final double x = phaseDegrees / 100;
  return c0 + x * (c1 + x * (c2 + x * c3)) + 5 * _log10(heliocentricAu * geocentricAu);
}

/// Tilt of Saturn's rings seen from Earth, degrees, from Saturn's geocentric
/// ecliptic longitude and latitude of date and TT days since J2000 (Schlyter).
double saturnRingTiltDegrees({
  required double eclipticLongitudeDegrees,
  required double eclipticLatitudeDegrees,
  required double ttDaysSinceJ2000,
}) {
  const double ir = 28.06 * math.pi / 180;
  final double nr = (169.51 + 3.82e-5 * ttDaysSinceJ2000) * math.pi / 180;
  final double lat = eclipticLatitudeDegrees * math.pi / 180;
  final double lon = eclipticLongitudeDegrees * math.pi / 180;
  return math.asin(math.sin(lat) * math.cos(ir) - math.cos(lat) * math.sin(ir) * math.sin(lon - nr)) * 180 / math.pi;
}

double _log10(double x) => math.log(x) / math.ln10;
