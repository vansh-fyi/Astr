// SGP4 orbit propagation, translated to Dart from the C++ source distributed
// with:
//
//   D. A. Vallado, P. Crawford, R. Hujsak and T. S. Kelso,
//   "Revisiting Spacetrack Report #3", AIAA 2006-6753.
//   https://celestrak.org/publications/AIAA/2006-6753/
//   AIAA-2006-6753.zip, sgp4/cpp/SGP4/SGP4/SGP4.cpp, SHA-256
//   2ee7ad0e8f201e8251894083fe21e33a7aace2f43c871bf04357eb44a891b06e
//
// The publisher states that the code has no licence and may be used for any
// purpose with citation (docs/satellite-qualification.md). This is a
// translation, not the authors' code: WGS72 constants and AFSPC compatible
// mode only, no element parsing, and no state kept between evaluations.
// Variable names follow the source so the two can be read side by side.
import 'dart:math' as math;

const double _twoPi = 2 * math.pi;

// WGS72, the constants the public element sets are fitted with.
const double _mu = 398600.8;
const double _radiusKm = 6378.135;
final double _xke = 60 / math.sqrt(_radiusKm * _radiusKm * _radiusKm / _mu);
const double _j2 = 0.001082616;
const double _j3 = -0.00000253881;
const double _j4 = -0.00000165597;
const double _j3oj2 = _j3 / _j2;
const double _x2o3 = 2 / 3;

/// Greenwich mean sidereal time of 1982, radians, for a UT1 Julian date. It is
/// the angle from the SGP4 frame (TEME) to the Earth-fixed frame.
double greenwichMeanSiderealTime1982(double julianDateUt1) {
  final double t = (julianDateUt1 - 2451545) / 36525;
  final double seconds =
      -6.2e-6 * t * t * t + 0.093104 * t * t + (876600.0 * 3600 + 8640184.812866) * t + 67310.54841;
  final double angle = (seconds * math.pi / 180 / 240).remainder(_twoPi);
  return angle < 0 ? angle + _twoPi : angle;
}

/// Why the model could not give a state.
enum Sgp4Failure {
  /// The mean eccentricity left the model's range.
  meanEccentricity,

  /// The mean motion is no longer positive.
  meanMotion,

  /// The perturbed eccentricity left the range 0 to 1.
  perturbedEccentricity,

  /// The semi-latus rectum is negative.
  semiLatusRectum,

  /// The object is below the Earth's surface.
  decayed,

  /// The element values are outside their physical range.
  invalidElements,
}

class Sgp4Exception implements Exception {
  const Sgp4Exception(this.failure);

  final Sgp4Failure failure;

  @override
  String toString() => 'Sgp4Exception: ${failure.name}';
}

/// A state in the true equator, mean equinox frame of its own instant (TEME).
typedef Sgp4State = ({List<double> positionKm, List<double> velocityKmPerSecond});

/// One element set, ready to evaluate at any time from its epoch, in any
/// order.
class Sgp4Propagator {
  /// Mean elements as published for SGP4. Throws an [Sgp4Exception] for values
  /// outside their physical range or ones the model cannot start from.
  Sgp4Propagator({
    required DateTime epochUtc,
    required double meanMotionRevolutionsPerDay,
    required double eccentricity,
    required double inclinationDegrees,
    required double ascendingNodeDegrees,
    required double argumentOfPericenterDegrees,
    required double meanAnomalyDegrees,
    required double bstar,
  })  : _ecco = eccentricity,
        _inclo = inclinationDegrees * math.pi / 180,
        _nodeo = ascendingNodeDegrees * math.pi / 180,
        _argpo = argumentOfPericenterDegrees * math.pi / 180,
        _mo = meanAnomalyDegrees * math.pi / 180,
        _bstar = bstar {
    final List<double> numbers = <double>[
      meanMotionRevolutionsPerDay,
      eccentricity,
      inclinationDegrees,
      ascendingNodeDegrees,
      argumentOfPericenterDegrees,
      meanAnomalyDegrees,
      bstar,
    ];
    if (!epochUtc.isUtc ||
        numbers.any((double v) => !v.isFinite) ||
        meanMotionRevolutionsPerDay <= 0 ||
        eccentricity < 0 ||
        eccentricity >= 1 ||
        inclinationDegrees < 0 ||
        inclinationDegrees > 180) {
      throw const Sgp4Exception(Sgp4Failure.invalidElements);
    }
    _initialise(meanMotionRevolutionsPerDay * _twoPi / 1440,
        epochUtc.difference(DateTime.utc(1949, 12, 31)).inMicroseconds / Duration.microsecondsPerDay);
  }

  final double _ecco;
  final double _inclo;
  final double _nodeo;
  final double _argpo;
  final double _mo;
  final double _bstar;

  late final double _no;
  late final double _a;
  late final bool _isimp;
  late final double _aycof;
  late final double _con41;
  late final double _cc1;
  late final double _cc4;
  late final double _cc5;
  late final double _d2;
  late final double _d3;
  late final double _d4;
  late final double _delmo;
  late final double _eta;
  late final double _argpdot;
  late final double _omgcof;
  late final double _sinmao;
  late final double _t2cof;
  late final double _t3cof;
  late final double _t4cof;
  late final double _t5cof;
  late final double _x1mth2;
  late final double _x7thm1;
  late final double _mdot;
  late final double _nodedot;
  late final double _xlcof;
  late final double _xmcof;
  late final double _nodecf;

  /// Minutes for one revolution.
  double get periodMinutes => _twoPi / _no;

  /// Height of the mean perigee above the model's equatorial radius.
  double get perigeeAltitudeKm => (_a * (1 - _ecco) - 1) * _radiusKm;

  void _initialise(double noKozai, double epochDays) {
    // initl: recover the mean motion the theory uses.
    final double eccsq = _ecco * _ecco;
    final double omeosq = 1 - eccsq;
    final double rteosq = math.sqrt(omeosq);
    final double cosio = math.cos(_inclo);
    final double cosio2 = cosio * cosio;
    final double ak = math.pow(_xke / noKozai, _x2o3).toDouble();
    final double d1 = 0.75 * _j2 * (3 * cosio2 - 1) / (rteosq * omeosq);
    double del = d1 / (ak * ak);
    final double adel = ak * (1 - del * del - del * (1.0 / 3.0 + 134 * del * del / 81));
    del = d1 / (adel * adel);
    _no = noKozai / (1 + del);

    final double ao = math.pow(_xke / _no, _x2o3).toDouble();
    final double sinio = math.sin(_inclo);
    final double po = ao * omeosq;
    final double con42 = 1 - 5 * cosio2;
    _con41 = -con42 - cosio2 - cosio2;
    final double posq = po * po;
    final double rp = ao * (1 - _ecco);
    _a = ao;

    const double ss = 78 / _radiusKm + 1;
    const double qzms2ttemp = (120 - 78) / _radiusKm;
    const double qzms2t = qzms2ttemp * qzms2ttemp * qzms2ttemp * qzms2ttemp;

    final bool isimp = rp < 220 / _radiusKm + 1;
    double sfour = ss;
    double qzms24 = qzms2t;
    final double perige = (rp - 1) * _radiusKm;
    // Below 156 km perigee, s and qoms2t are altered.
    if (perige < 156) {
      sfour = perige < 98 ? 20 : perige - 78;
      final double qzms24temp = (120 - sfour) / _radiusKm;
      qzms24 = qzms24temp * qzms24temp * qzms24temp * qzms24temp;
      sfour = sfour / _radiusKm + 1;
    }
    final double pinvsq = 1 / posq;
    final double tsi = 1 / (ao - sfour);
    _eta = ao * _ecco * tsi;
    final double etasq = _eta * _eta;
    final double eeta = _ecco * _eta;
    final double psisq = (1 - etasq).abs();
    final double coef = qzms24 * math.pow(tsi, 4);
    final double coef1 = coef / math.pow(psisq, 3.5);
    final double cc2 = coef1 *
        _no *
        (ao * (1 + 1.5 * etasq + eeta * (4 + etasq)) +
            0.375 * _j2 * tsi / psisq * _con41 * (8 + 3 * etasq * (8 + etasq)));
    _cc1 = _bstar * cc2;
    double cc3 = 0;
    if (_ecco > 1.0e-4) cc3 = -2 * coef * tsi * _j3oj2 * _no * sinio / _ecco;
    _x1mth2 = 1 - cosio2;
    _cc4 = 2 *
        _no *
        coef1 *
        ao *
        omeosq *
        (_eta * (2 + 0.5 * etasq) +
            _ecco * (0.5 + 2 * etasq) -
            _j2 *
                tsi /
                (ao * psisq) *
                (-3 * _con41 * (1 - 2 * eeta + etasq * (1.5 - 0.5 * eeta)) +
                    0.75 * _x1mth2 * (2 * etasq - eeta * (1 + etasq)) * math.cos(2 * _argpo)));
    _cc5 = 2 * coef1 * ao * omeosq * (1 + 2.75 * (etasq + eeta) + eeta * etasq);
    final double cosio4 = cosio2 * cosio2;
    final double temp1 = 1.5 * _j2 * pinvsq * _no;
    final double temp2 = 0.5 * temp1 * _j2 * pinvsq;
    final double temp3 = -0.46875 * _j4 * pinvsq * pinvsq * _no;
    _mdot = _no +
        0.5 * temp1 * rteosq * _con41 +
        0.0625 * temp2 * rteosq * (13 - 78 * cosio2 + 137 * cosio4);
    _argpdot = -0.5 * temp1 * con42 +
        0.0625 * temp2 * (7 - 114 * cosio2 + 395 * cosio4) +
        temp3 * (3 - 36 * cosio2 + 49 * cosio4);
    final double xhdot1 = -temp1 * cosio;
    _nodedot = xhdot1 + (0.5 * temp2 * (4 - 19 * cosio2) + 2 * temp3 * (3 - 7 * cosio2)) * cosio;
    _omgcof = _bstar * cc3 * math.cos(_argpo);
    _xmcof = _ecco > 1.0e-4 ? -_x2o3 * coef * _bstar / eeta : 0;
    _nodecf = 3.5 * omeosq * xhdot1 * _cc1;
    _t2cof = 1.5 * _cc1;
    _xlcof = _longPeriodXlcof(sinio, cosio);
    _aycof = -0.5 * _j3oj2 * sinio;
    final double delmotemp = 1 + _eta * math.cos(_mo);
    _delmo = delmotemp * delmotemp * delmotemp;
    _sinmao = math.sin(_mo);
    _x7thm1 = 7 * cosio2 - 1;

    if (periodMinutes >= 225) {
      throw UnsupportedError('The deep-space branches are not built yet');
    }
    _isimp = isimp;

    if (!isimp) {
      final double cc1sq = _cc1 * _cc1;
      _d2 = 4 * ao * tsi * cc1sq;
      final double temp = _d2 * tsi * _cc1 / 3;
      _d3 = (17 * ao + sfour) * temp;
      _d4 = 0.5 * temp * ao * tsi * (221 * ao + 31 * sfour) * _cc1;
      _t3cof = _d2 + 2 * cc1sq;
      _t4cof = 0.25 * (3 * _d3 + _cc1 * (12 * _d2 + 10 * cc1sq));
      _t5cof = 0.2 * (3 * _d4 + 12 * _cc1 * _d3 + 6 * _d2 * _d2 + 15 * cc1sq * (2 * _d2 + cc1sq));
    }

    // The source evaluates once at the epoch, so elements that cannot be
    // propagated at all are refused here.
    propagate(0);
  }

  static double _longPeriodXlcof(double sinip, double cosip) {
    // Divide by zero guard for an inclination of 180 degrees.
    final double divisor = (cosip + 1).abs() > 1.5e-12 ? 1 + cosip : 1.5e-12;
    return -0.25 * _j3oj2 * sinip * (3 + 5 * cosip) / divisor;
  }

  /// The TEME state [minutes] after the epoch (negative before it). Throws an
  /// [Sgp4Exception] where the model gives none.
  Sgp4State propagate(double minutes) {
    final double t = minutes;
    final double vkmpersec = _radiusKm * _xke / 60;

    // Secular gravity and atmospheric drag.
    final double xmdf = _mo + _mdot * t;
    final double argpdf = _argpo + _argpdot * t;
    final double nodedf = _nodeo + _nodedot * t;
    double argpm = argpdf;
    double mm = xmdf;
    final double t2 = t * t;
    double nodem = nodedf + _nodecf * t2;
    double tempa = 1 - _cc1 * t;
    double tempe = _bstar * _cc4 * t;
    double templ = _t2cof * t2;

    if (!_isimp) {
      final double delomg = _omgcof * t;
      final double delmtemp = 1 + _eta * math.cos(xmdf);
      final double delm = _xmcof * (delmtemp * delmtemp * delmtemp - _delmo);
      final double temp = delomg + delm;
      mm = xmdf + temp;
      argpm = argpdf - temp;
      final double t3 = t2 * t;
      final double t4 = t3 * t;
      tempa = tempa - _d2 * t2 - _d3 * t3 - _d4 * t4;
      tempe = tempe + _bstar * _cc5 * (math.sin(mm) - _sinmao);
      templ = templ + _t3cof * t3 + t4 * (_t4cof + t * _t5cof);
    }

    double nm = _no;
    double em = _ecco;
    final double inclm = _inclo;

    if (nm <= 0) throw const Sgp4Exception(Sgp4Failure.meanMotion);
    final double am = math.pow(_xke / nm, _x2o3).toDouble() * tempa * tempa;
    nm = _xke / math.pow(am, 1.5);
    em = em - tempe;
    if (em >= 1 || em < -0.001) throw const Sgp4Exception(Sgp4Failure.meanEccentricity);
    if (em < 1.0e-6) em = 1.0e-6;
    mm = mm + _no * templ;
    double xlm = mm + argpm + nodem;
    nodem = nodem.remainder(_twoPi);
    argpm = argpm.remainder(_twoPi);
    xlm = xlm.remainder(_twoPi);
    mm = (xlm - argpm - nodem).remainder(_twoPi);

    final double ep = em;
    final double xincp = inclm;
    final double argpp = argpm;
    final double nodep = nodem;
    final double mp = mm;
    final double sinip = math.sin(inclm);
    final double cosip = math.cos(inclm);
    final double aycof = _aycof;
    final double xlcof = _xlcof;
    final double con41 = _con41;
    final double x1mth2 = _x1mth2;
    final double x7thm1 = _x7thm1;

    // Long period periodics.
    final double axnl = ep * math.cos(argpp);
    double temp = 1 / (am * (1 - ep * ep));
    final double aynl = ep * math.sin(argpp) + temp * aycof;
    final double xl = mp + argpp + nodep + temp * xlcof * axnl;

    // Kepler's equation.
    final double u = (xl - nodep).remainder(_twoPi);
    double eo1 = u;
    double tem5 = 9999.9;
    double sineo1 = 0;
    double coseo1 = 0;
    for (int ktr = 1; tem5.abs() >= 1.0e-12 && ktr <= 10; ktr++) {
      sineo1 = math.sin(eo1);
      coseo1 = math.cos(eo1);
      tem5 = 1 - coseo1 * axnl - sineo1 * aynl;
      tem5 = (u - aynl * coseo1 + axnl * sineo1 - eo1) / tem5;
      if (tem5.abs() >= 0.95) tem5 = tem5 > 0 ? 0.95 : -0.95;
      eo1 = eo1 + tem5;
    }

    // Short period preliminary quantities.
    final double ecose = axnl * coseo1 + aynl * sineo1;
    final double esine = axnl * sineo1 - aynl * coseo1;
    final double el2 = axnl * axnl + aynl * aynl;
    final double pl = am * (1 - el2);
    if (pl < 0) throw const Sgp4Exception(Sgp4Failure.semiLatusRectum);

    final double rl = am * (1 - ecose);
    final double rdotl = math.sqrt(am) * esine / rl;
    final double rvdotl = math.sqrt(pl) / rl;
    final double betal = math.sqrt(1 - el2);
    temp = esine / (1 + betal);
    final double sinu = am / rl * (sineo1 - aynl - axnl * temp);
    final double cosu = am / rl * (coseo1 - axnl + aynl * temp);
    double su = math.atan2(sinu, cosu);
    final double sin2u = (cosu + cosu) * sinu;
    final double cos2u = 1 - 2 * sinu * sinu;
    temp = 1 / pl;
    final double temp1 = 0.5 * _j2 * temp;
    final double temp2 = temp1 * temp;

    // Short period periodics.
    final double mrt = rl * (1 - 1.5 * temp2 * betal * con41) + 0.5 * temp1 * x1mth2 * cos2u;
    su = su - 0.25 * temp2 * x7thm1 * sin2u;
    final double xnode = nodep + 1.5 * temp2 * cosip * sin2u;
    final double xinc = xincp + 1.5 * temp2 * cosip * sinip * cos2u;
    final double mvt = rdotl - nm * temp1 * x1mth2 * sin2u / _xke;
    final double rvdot = rvdotl + nm * temp1 * (x1mth2 * cos2u + 1.5 * con41) / _xke;

    // Orientation vectors.
    final double sinsu = math.sin(su);
    final double cossu = math.cos(su);
    final double snod = math.sin(xnode);
    final double cnod = math.cos(xnode);
    final double sini = math.sin(xinc);
    final double cosi = math.cos(xinc);
    final double xmx = -snod * cosi;
    final double xmy = cnod * cosi;
    final double ux = xmx * sinsu + cnod * cossu;
    final double uy = xmy * sinsu + snod * cossu;
    final double uz = sini * sinsu;
    final double vx = xmx * cossu - cnod * sinsu;
    final double vy = xmy * cossu - snod * sinsu;
    final double vz = sini * cossu;

    if (mrt < 1) throw const Sgp4Exception(Sgp4Failure.decayed);
    return (
      positionKm: <double>[mrt * ux * _radiusKm, mrt * uy * _radiusKm, mrt * uz * _radiusKm],
      velocityKmPerSecond: <double>[
        (mvt * ux + rvdot * vx) * vkmpersec,
        (mvt * uy + rvdot * vy) * vkmpersec,
        (mvt * uz + rvdot * vz) * vkmpersec,
      ],
    );
  }
}
