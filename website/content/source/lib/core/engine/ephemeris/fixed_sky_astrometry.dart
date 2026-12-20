import 'dart:math' as math;

import 'visual_magnitude.dart' show kmPerAu;

/// Time-dependent directions of catalogue records outside the solar system
/// (docs/fixed-sky-qualification.md).
///
/// The model is uniform straight-line space motion from the catalogue epoch,
/// held as a position and a velocity in ICRS. The velocity is built from the
/// local east and north unit vectors, so nothing is divided by cos(dec) and the
/// poles are not singular. Annual parallax is applied only where a positive
/// parallax is measured. Orbital motion in a multiple star system, light
/// deflection and refraction are not modelled.

/// Proper motion in milliarcseconds per Julian year. The right ascension part
/// is mu alpha star, which already includes cos(dec), as Hipparcos and Gaia
/// publish it.
class ProperMotion {
  const ProperMotion({required this.raCosDecMasPerYear, required this.decMasPerYear});

  final double raCosDecMasPerYear;
  final double decMasPerYear;
}

/// One catalogue record: an ICRS position at [epochJulianYear] with whatever
/// motion was measured. A missing value stays null and is never assumed.
class FixedSkyInput {
  const FixedSkyInput({
    required this.sourceId,
    required this.source,
    required this.raDegrees,
    required this.decDegrees,
    required this.epochJulianYear,
    this.properMotion,
    this.parallaxMas,
    this.radialVelocityKmPerSecond,
  });

  /// A stored direction with no measured motion, such as a catalogue centre.
  /// It is the same direction at every instant.
  const FixedSkyInput.stationary({
    required this.raDegrees,
    required this.decDegrees,
    this.sourceId = 'stored direction',
    this.source = 'Stored direction without measured motion',
  })  : epochJulianYear = 2000,
        properMotion = null,
        parallaxMas = null,
        radialVelocityKmPerSecond = null;

  /// The identifier in [source], such as `HIP 69673`.
  final String sourceId;

  /// The catalogue, release and credit.
  final String source;

  final double raDegrees;
  final double decDegrees;

  /// Julian epoch of the position in TT, such as 1991.25 for Hipparcos.
  final double epochJulianYear;

  final ProperMotion? properMotion;

  /// Annual parallax. Null, zero or negative means the distance is unknown.
  final double? parallaxMas;

  /// Positive receding. It only changes the direction when the distance is known.
  final double? radialVelocityKmPerSecond;

  /// A positive parallax, or null when the distance is unknown.
  double? get measuredParallaxMas => (parallaxMas ?? 0) > 0 ? parallaxMas : null;

  /// Whether this record ever points anywhere but its stored direction.
  bool get isStationary => properMotion == null && measuredParallaxMas == null;

  /// Finite values inside physical bounds. The bounds are generous: the
  /// largest known proper motion is about 10,400 mas a year and the largest
  /// parallax about 768 mas.
  bool get isValid {
    bool within(double value, double low, double high) => value.isFinite && value >= low && value <= high;
    final ProperMotion? motion = properMotion;
    final double? parallax = parallaxMas;
    final double? radial = radialVelocityKmPerSecond;
    return within(raDegrees, 0, 360) &&
        within(decDegrees, -90, 90) &&
        within(epochJulianYear, 1900, 2100) &&
        (motion == null ||
            within(motion.raCosDecMasPerYear, -100000, 100000) && within(motion.decMasPerYear, -100000, 100000)) &&
        (parallax == null || parallax.isFinite && parallax <= 1000) &&
        (radial == null || within(radial, -10000, 10000));
  }
}

/// An ICRS direction in degrees, right ascension from 0 up to 360.
typedef FixedSkyDirection = ({double raDegrees, double decDegrees});

const double _secondsPerJulianYear = 365.25 * 86400;
const double _radiansPerMas = math.pi / (180 * 3600 * 1000);

/// Where [input] is seen at [tdbSeconds] from J2000 by an observer at
/// [observerPositionKm] from the solar-system barycentre, in ICRS axes.
///
/// A stationary record is returned exactly as stored. Throws [ArgumentError]
/// for an invalid record or a non-finite instant or position.
FixedSkyDirection fixedSkyDirectionAt(
  FixedSkyInput input,
  double tdbSeconds, {
  required List<double> observerPositionKm,
}) {
  if (!input.isValid) throw ArgumentError.value(input.sourceId, 'input', 'Invalid fixed-sky record');
  if (!tdbSeconds.isFinite ||
      observerPositionKm.length != 3 ||
      !observerPositionKm.every((double value) => value.isFinite)) {
    throw ArgumentError('Expected a finite instant and observer position');
  }
  if (input.isStationary) return (raDegrees: input.raDegrees, decDegrees: input.decDegrees);

  final double ra = input.raDegrees * math.pi / 180;
  final double dec = input.decDegrees * math.pi / 180;
  final List<double> toStar = <double>[math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec)];
  final List<double> east = <double>[-math.sin(ra), math.cos(ra), 0];
  final List<double> north = <double>[
    -math.sin(dec) * math.cos(ra),
    -math.sin(dec) * math.sin(ra),
    math.cos(dec),
  ];
  final double eastRate = (input.properMotion?.raCosDecMasPerYear ?? 0) * _radiansPerMas;
  final double northRate = (input.properMotion?.decMasPerYear ?? 0) * _radiansPerMas;
  final double years = 2000 + tdbSeconds / _secondsPerJulianYear - input.epochJulianYear;

  final double? parallax = input.measuredParallaxMas;
  // Without a distance the star is taken as infinitely far: unit vectors.
  final double distanceAu = parallax == null ? 1 : 1 / (parallax * _radiansPerMas);
  final double radialAuPerYear =
      parallax == null ? 0 : (input.radialVelocityKmPerSecond ?? 0) * _secondsPerJulianYear / kmPerAu;
  final List<double> seen = List<double>.generate(3, (int i) {
    final double moved = distanceAu * toStar[i] +
        years * (distanceAu * (eastRate * east[i] + northRate * north[i]) + radialAuPerYear * toStar[i]);
    return parallax == null ? moved : moved - observerPositionKm[i] / kmPerAu;
  });

  final double equatorial = math.sqrt(seen[0] * seen[0] + seen[1] * seen[1]);
  return (
    raDegrees: (math.atan2(seen[1], seen[0]) * 180 / math.pi) % 360,
    decDegrees: math.atan2(seen[2], equatorial) * 180 / math.pi,
  );
}
