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
  _DeepSpace? _deep;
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

  /// Whether the period reaches 225 minutes, where the theory adds the pull of
  /// the Sun and Moon (SDP4).
  bool get isDeepSpace => _deep != null;

  /// 0 for none, 1 for the one-day and 2 for the half-day resonance with the
  /// Earth's rotation.
  int get resonance => _deep?.irez ?? 0;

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

    final bool deep = periodMinutes >= 225;
    _isimp = isimp || deep;
    if (deep) {
      _deep = _DeepSpace(
        epochDays: epochDays,
        ecco: _ecco,
        inclo: _inclo,
        nodeo: _nodeo,
        argpo: _argpo,
        mo: _mo,
        no: _no,
        mdot: _mdot,
        nodedot: _nodedot,
        argpdot: _argpdot,
      );
    }

    if (!_isimp) {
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

  /// The mean elements [t] minutes after the epoch: secular gravity and drag,
  /// with the secular and resonance terms of the Sun and Moon.
  ({double am, double em, double argpm, double inclm, double mm, double nodem, double nm, double tempa}) _secular(
      double t) {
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
    double inclm = _inclo;
    final _DeepSpace? deep = _deep;
    if (deep != null) {
      final _Mean mean = deep.secular(t, em: em, argpm: argpm, inclm: inclm, mm: mm, nodem: nodem, nm: nm);
      (em, argpm, inclm, mm, nodem, nm) = (mean.em, mean.argpm, mean.inclm, mean.mm, mean.nodem, mean.nm);
    }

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
    return (am: am, em: em, argpm: argpm, inclm: inclm, mm: mm, nodem: nodem, nm: nm, tempa: tempa);
  }

  /// Height of the mean perigee above the equatorial radius [minutes] after
  /// the epoch. Drag only lowers it, so it keeps saying that an orbit has
  /// reached the ground after [propagate] would again give a state.
  double meanPerigeeAltitudeKmAt(double minutes) {
    final (:double am, :double em, argpm: _, inclm: _, mm: _, nodem: _, nm: _, :double tempa) = _secular(minutes);
    // Past the end of the drag series the semi-major axis would grow again.
    return tempa <= 0 ? -_radiusKm : (am * (1 - em) - 1) * _radiusKm;
  }

  /// The TEME state [minutes] after the epoch (negative before it). Throws an
  /// [Sgp4Exception] where the model gives none.
  Sgp4State propagate(double minutes) {
    final double t = minutes;
    final double vkmpersec = _radiusKm * _xke / 60;
    final (:double am, :double em, :double argpm, :double inclm, :double mm, :double nodem, :double nm, tempa: _) =
        _secular(t);
    final _DeepSpace? deep = _deep;

    double ep = em;
    double xincp = inclm;
    double argpp = argpm;
    double nodep = nodem;
    double mp = mm;
    double sinip = math.sin(inclm);
    double cosip = math.cos(inclm);
    double aycof = _aycof;
    double xlcof = _xlcof;
    double con41 = _con41;
    double x1mth2 = _x1mth2;
    double x7thm1 = _x7thm1;
    if (deep != null) {
      // Lunar and solar periodics, and the terms that follow the inclination.
      final _Mean mean = deep.periodics(t, ep: ep, inclp: xincp, nodep: nodep, argpp: argpp, mp: mp);
      (ep, xincp, nodep, argpp, mp) = (mean.em, mean.inclm, mean.nodem, mean.argpm, mean.mm);
      if (xincp < 0) {
        xincp = -xincp;
        nodep = nodep + math.pi;
        argpp = argpp - math.pi;
      }
      if (ep < 0 || ep > 1) throw const Sgp4Exception(Sgp4Failure.perturbedEccentricity);
      sinip = math.sin(xincp);
      cosip = math.cos(xincp);
      aycof = -0.5 * _j3oj2 * sinip;
      xlcof = _longPeriodXlcof(sinip, cosip);
      final double cosisq = cosip * cosip;
      con41 = 3 * cosisq - 1;
      x1mth2 = 1 - cosisq;
      x7thm1 = 7 * cosisq - 1;
    }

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

/// The mean elements one deep-space step works on.
typedef _Mean = ({double em, double argpm, double inclm, double mm, double nodem, double nm});

/// The Sun and Moon terms of SDP4 and the Earth resonance integrator: the
/// source's dscom, dsinit, dspace and dpper.
final class _DeepSpace {
  _DeepSpace({
    required double epochDays,
    required double ecco,
    required this.inclo,
    required double nodeo,
    required this.argpo,
    required double mo,
    required this.no,
    required double mdot,
    required double nodedot,
    required this.argpdot,
  }) {
    gsto = greenwichMeanSiderealTime1982(epochDays + 2433281.5);
    _lunarSolar(epochDays, ecco, nodeo);
    _resonances(ecco, nodeo, mo, mdot, nodedot);
  }

  static const double _zes = 0.01675;
  static const double _zel = 0.05490;
  static const double _zns = 1.19459e-5;
  static const double _znl = 1.5835218e-4;

  /// Earth rotation, radians a minute.
  static const double _rptim = 4.37526908801129966e-3;

  final double inclo;
  final double argpo;
  final double no;
  final double argpdot;
  late final double gsto;

  // Periodic coefficients.
  late final double _e3;
  late final double _ee2;
  late final double _se2;
  late final double _se3;
  late final double _sgh2;
  late final double _sgh3;
  late final double _sgh4;
  late final double _sh2;
  late final double _sh3;
  late final double _si2;
  late final double _si3;
  late final double _sl2;
  late final double _sl3;
  late final double _sl4;
  late final double _xgh2;
  late final double _xgh3;
  late final double _xgh4;
  late final double _xh2;
  late final double _xh3;
  late final double _xi2;
  late final double _xi3;
  late final double _xl2;
  late final double _xl3;
  late final double _xl4;
  late final double _zmol;
  late final double _zmos;

  // Values the resonance terms start from, one for the Sun and one for the Moon.
  late final _Body _sun;
  late final _Body _moon;

  // Secular rates and resonance terms.
  late final int irez;
  late final double _dedt;
  late final double _didt;
  late final double _dmdt;
  late final double _dnodt;
  late final double _domdt;
  double _del1 = 0;
  double _del2 = 0;
  double _del3 = 0;
  double _xfact = 0;
  double _xlamo = 0;
  double _d2201 = 0;
  double _d2211 = 0;
  double _d3210 = 0;
  double _d3222 = 0;
  double _d4410 = 0;
  double _d4422 = 0;
  double _d5220 = 0;
  double _d5232 = 0;
  double _d5421 = 0;
  double _d5433 = 0;

  void _lunarSolar(double epochDays, double ecco, double nodeo) {
    const double c1ss = 2.9864797e-6;
    const double c1l = 4.7968065e-7;
    const double zsinis = 0.39785416;
    const double zcosis = 0.91744867;
    const double zcosgs = 0.1945905;
    const double zsings = -0.98088458;

    final double nm = no;
    final double em = ecco;
    final double snodm = math.sin(nodeo);
    final double cnodm = math.cos(nodeo);
    final double sinomm = math.sin(argpo);
    final double cosomm = math.cos(argpo);
    final double sinim = math.sin(inclo);
    final double cosim = math.cos(inclo);
    final double emsq = em * em;
    final double betasq = 1 - emsq;
    final double rtemsq = math.sqrt(betasq);

    final double day = epochDays + 18261.5;
    final double xnodce = (4.5236020 - 9.2422029e-4 * day).remainder(_twoPi);
    final double stem = math.sin(xnodce);
    final double ctem = math.cos(xnodce);
    final double zcosil = 0.91375164 - 0.03568096 * ctem;
    final double zsinil = math.sqrt(1 - zcosil * zcosil);
    final double zsinhl = 0.089683511 * stem / zsinil;
    final double zcoshl = math.sqrt(1 - zsinhl * zsinhl);
    final double gam = 5.8351514 + 0.0019443680 * day;
    double zx = 0.39785416 * stem / zsinil;
    final double zy = zcoshl * ctem + 0.91744867 * zsinhl * stem;
    zx = math.atan2(zx, zy);
    zx = gam + zx - xnodce;
    final double zcosgl = math.cos(zx);
    final double zsingl = math.sin(zx);

    _Body third(double zcosg, double zsing, double zcosi, double zsini, double zcosh, double zsinh, double cc) {
      final double a1 = zcosg * zcosh + zsing * zcosi * zsinh;
      final double a3 = -zsing * zcosh + zcosg * zcosi * zsinh;
      final double a7 = -zcosg * zsinh + zsing * zcosi * zcosh;
      final double a8 = zsing * zsini;
      final double a9 = zsing * zsinh + zcosg * zcosi * zcosh;
      final double a10 = zcosg * zsini;
      final double a2 = cosim * a7 + sinim * a8;
      final double a4 = cosim * a9 + sinim * a10;
      final double a5 = -sinim * a7 + cosim * a8;
      final double a6 = -sinim * a9 + cosim * a10;

      final double x1 = a1 * cosomm + a2 * sinomm;
      final double x2 = a3 * cosomm + a4 * sinomm;
      final double x3 = -a1 * sinomm + a2 * cosomm;
      final double x4 = -a3 * sinomm + a4 * cosomm;
      final double x5 = a5 * sinomm;
      final double x6 = a6 * sinomm;
      final double x7 = a5 * cosomm;
      final double x8 = a6 * cosomm;

      final double z31 = 12 * x1 * x1 - 3 * x3 * x3;
      final double z32 = 24 * x1 * x2 - 6 * x3 * x4;
      final double z33 = 12 * x2 * x2 - 3 * x4 * x4;
      double z1 = 3 * (a1 * a1 + a2 * a2) + z31 * emsq;
      double z2 = 6 * (a1 * a3 + a2 * a4) + z32 * emsq;
      double z3 = 3 * (a3 * a3 + a4 * a4) + z33 * emsq;
      final double z11 = -6 * a1 * a5 + emsq * (-24 * x1 * x7 - 6 * x3 * x5);
      final double z12 = -6 * (a1 * a6 + a3 * a5) + emsq * (-24 * (x2 * x7 + x1 * x8) - 6 * (x3 * x6 + x4 * x5));
      final double z13 = -6 * a3 * a6 + emsq * (-24 * x2 * x8 - 6 * x4 * x6);
      final double z21 = 6 * a2 * a5 + emsq * (24 * x1 * x5 - 6 * x3 * x7);
      final double z22 = 6 * (a4 * a5 + a2 * a6) + emsq * (24 * (x2 * x5 + x1 * x6) - 6 * (x4 * x7 + x3 * x8));
      final double z23 = 6 * a4 * a6 + emsq * (24 * x2 * x6 - 6 * x4 * x8);
      z1 = z1 + z1 + betasq * z31;
      z2 = z2 + z2 + betasq * z32;
      z3 = z3 + z3 + betasq * z33;
      final double s3 = cc * (1 / nm);
      final double s2 = -0.5 * s3 / rtemsq;
      final double s4 = s3 * rtemsq;
      return (
        s1: -15 * em * s4,
        s2: s2,
        s3: s3,
        s4: s4,
        s5: x1 * x3 + x2 * x4,
        s6: x2 * x3 + x1 * x4,
        s7: x2 * x4 - x1 * x3,
        z1: z1,
        z2: z2,
        z3: z3,
        z11: z11,
        z12: z12,
        z13: z13,
        z21: z21,
        z22: z22,
        z23: z23,
        z31: z31,
        z32: z32,
        z33: z33,
      );
    }

    _sun = third(zcosgs, zsings, zcosis, zsinis, cnodm, snodm, c1ss);
    _moon = third(zcosgl, zsingl, zcosil, zsinil, zcoshl * cnodm + zsinhl * snodm,
        snodm * zcoshl - cnodm * zsinhl, c1l);

    _zmol = (4.7199672 + 0.22997150 * day - gam).remainder(_twoPi);
    _zmos = (6.2565837 + 0.017201977 * day).remainder(_twoPi);

    final _Body sun = _sun;
    final _Body moon = _moon;
    _se2 = 2 * sun.s1 * sun.s6;
    _se3 = 2 * sun.s1 * sun.s7;
    _si2 = 2 * sun.s2 * sun.z12;
    _si3 = 2 * sun.s2 * (sun.z13 - sun.z11);
    _sl2 = -2 * sun.s3 * sun.z2;
    _sl3 = -2 * sun.s3 * (sun.z3 - sun.z1);
    _sl4 = -2 * sun.s3 * (-21 - 9 * emsq) * _zes;
    _sgh2 = 2 * sun.s4 * sun.z32;
    _sgh3 = 2 * sun.s4 * (sun.z33 - sun.z31);
    _sgh4 = -18 * sun.s4 * _zes;
    _sh2 = -2 * sun.s2 * sun.z22;
    _sh3 = -2 * sun.s2 * (sun.z23 - sun.z21);

    _ee2 = 2 * moon.s1 * moon.s6;
    _e3 = 2 * moon.s1 * moon.s7;
    _xi2 = 2 * moon.s2 * moon.z12;
    _xi3 = 2 * moon.s2 * (moon.z13 - moon.z11);
    _xl2 = -2 * moon.s3 * moon.z2;
    _xl3 = -2 * moon.s3 * (moon.z3 - moon.z1);
    _xl4 = -2 * moon.s3 * (-21 - 9 * emsq) * _zel;
    _xgh2 = 2 * moon.s4 * moon.z32;
    _xgh3 = 2 * moon.s4 * (moon.z33 - moon.z31);
    _xgh4 = -18 * moon.s4 * _zel;
    _xh2 = -2 * moon.s2 * moon.z22;
    _xh3 = -2 * moon.s2 * (moon.z23 - moon.z21);
  }

  void _resonances(double ecco, double nodeo, double mo, double mdot, double nodedot) {
    const double q22 = 1.7891679e-6;
    const double q31 = 2.1460748e-6;
    const double q33 = 2.2123015e-7;
    const double root22 = 1.7891679e-6;
    const double root44 = 7.3636953e-9;
    const double root54 = 2.1765803e-9;
    const double root32 = 3.7393792e-7;
    const double root52 = 1.1428639e-7;

    final double nm = no;
    double em = ecco;
    final double eccsq = ecco * ecco;
    double emsq = eccsq;
    final double sinim = math.sin(inclo);
    final double cosim = math.cos(inclo);
    final _Body sun = _sun;
    final _Body moon = _moon;

    irez = (nm >= 8.26e-3 && nm <= 9.24e-3 && em >= 0.5)
        ? 2
        : (nm < 0.0052359877 && nm > 0.0034906585 ? 1 : 0);

    // Solar terms.
    final double ses = sun.s1 * _zns * sun.s5;
    final double sis = sun.s2 * _zns * (sun.z11 + sun.z13);
    final double sls = -_zns * sun.s3 * (sun.z1 + sun.z3 - 14 - 6 * emsq);
    final double sghs = sun.s4 * _zns * (sun.z31 + sun.z33 - 6);
    double shs = -_zns * sun.s2 * (sun.z21 + sun.z23);
    final bool equatorial = inclo < 5.2359877e-2 || inclo > math.pi - 5.2359877e-2;
    if (equatorial) shs = 0;
    if (sinim != 0) shs = shs / sinim;
    final double sgs = sghs - cosim * shs;

    // Lunar terms.
    _dedt = ses + moon.s1 * _znl * moon.s5;
    _didt = sis + moon.s2 * _znl * (moon.z11 + moon.z13);
    _dmdt = sls - _znl * moon.s3 * (moon.z1 + moon.z3 - 14 - 6 * emsq);
    final double sghl = moon.s4 * _znl * (moon.z31 + moon.z33 - 6);
    double shll = -_znl * moon.s2 * (moon.z21 + moon.z23);
    if (equatorial) shll = 0;
    double domdt = sgs + sghl;
    double dnodt = shs;
    if (sinim != 0) {
      domdt = domdt - cosim / sinim * shll;
      dnodt = dnodt + shll / sinim;
    }
    _domdt = domdt;
    _dnodt = dnodt;

    if (irez == 0) return;
    final double theta = gsto.remainder(_twoPi);
    final double aonv = math.pow(nm / _xke, _x2o3).toDouble();

    if (irez == 2) {
      // Half-day resonance.
      final double cosisq = cosim * cosim;
      em = ecco;
      emsq = eccsq;
      final double eoc = em * emsq;
      final double g201 = -0.306 - (em - 0.64) * 0.440;

      final double g211;
      final double g310;
      final double g322;
      final double g410;
      final double g422;
      final double g520;
      if (em <= 0.65) {
        g211 = 3.616 - 13.2470 * em + 16.2900 * emsq;
        g310 = -19.302 + 117.3900 * em - 228.4190 * emsq + 156.5910 * eoc;
        g322 = -18.9068 + 109.7927 * em - 214.6334 * emsq + 146.5816 * eoc;
        g410 = -41.122 + 242.6940 * em - 471.0940 * emsq + 313.9530 * eoc;
        g422 = -146.407 + 841.8800 * em - 1629.014 * emsq + 1083.4350 * eoc;
        g520 = -532.114 + 3017.977 * em - 5740.032 * emsq + 3708.2760 * eoc;
      } else {
        g211 = -72.099 + 331.819 * em - 508.738 * emsq + 266.724 * eoc;
        g310 = -346.844 + 1582.851 * em - 2415.925 * emsq + 1246.113 * eoc;
        g322 = -342.585 + 1554.908 * em - 2366.899 * emsq + 1215.972 * eoc;
        g410 = -1052.797 + 4758.686 * em - 7193.992 * emsq + 3651.957 * eoc;
        g422 = -3581.690 + 16178.110 * em - 24462.770 * emsq + 12422.520 * eoc;
        g520 = em > 0.715
            ? -5149.66 + 29936.92 * em - 54087.36 * emsq + 31324.56 * eoc
            : 1464.74 - 4664.75 * em + 3763.64 * emsq;
      }
      final double g533;
      final double g521;
      final double g532;
      if (em < 0.7) {
        g533 = -919.22770 + 4988.6100 * em - 9064.7700 * emsq + 5542.21 * eoc;
        g521 = -822.71072 + 4568.6173 * em - 8491.4146 * emsq + 5337.524 * eoc;
        g532 = -853.66600 + 4690.2500 * em - 8624.7700 * emsq + 5341.4 * eoc;
      } else {
        g533 = -37995.780 + 161616.52 * em - 229838.20 * emsq + 109377.94 * eoc;
        g521 = -51752.104 + 218913.95 * em - 309468.16 * emsq + 146349.42 * eoc;
        g532 = -40023.880 + 170470.89 * em - 242699.48 * emsq + 115605.82 * eoc;
      }

      final double sini2 = sinim * sinim;
      final double f220 = 0.75 * (1 + 2 * cosim + cosisq);
      final double f221 = 1.5 * sini2;
      final double f321 = 1.875 * sinim * (1 - 2 * cosim - 3 * cosisq);
      final double f322 = -1.875 * sinim * (1 + 2 * cosim - 3 * cosisq);
      final double f441 = 35 * sini2 * f220;
      final double f442 = 39.3750 * sini2 * sini2;
      final double f522 = 9.84375 *
          sinim *
          (sini2 * (1 - 2 * cosim - 5 * cosisq) + 0.33333333 * (-2 + 4 * cosim + 6 * cosisq));
      final double f523 = sinim *
          (4.92187512 * sini2 * (-2 - 4 * cosim + 10 * cosisq) + 6.56250012 * (1 + 2 * cosim - 3 * cosisq));
      final double f542 = 29.53125 * sinim * (2 - 8 * cosim + cosisq * (-12 + 8 * cosim + 10 * cosisq));
      final double f543 = 29.53125 * sinim * (-2 - 8 * cosim + cosisq * (12 + 8 * cosim - 10 * cosisq));
      final double xno2 = nm * nm;
      final double ainv2 = aonv * aonv;
      double temp1 = 3 * xno2 * ainv2;
      double temp = temp1 * root22;
      _d2201 = temp * f220 * g201;
      _d2211 = temp * f221 * g211;
      temp1 = temp1 * aonv;
      temp = temp1 * root32;
      _d3210 = temp * f321 * g310;
      _d3222 = temp * f322 * g322;
      temp1 = temp1 * aonv;
      temp = 2 * temp1 * root44;
      _d4410 = temp * f441 * g410;
      _d4422 = temp * f442 * g422;
      temp1 = temp1 * aonv;
      temp = temp1 * root52;
      _d5220 = temp * f522 * g520;
      _d5232 = temp * f523 * g532;
      temp = 2 * temp1 * root54;
      _d5421 = temp * f542 * g521;
      _d5433 = temp * f543 * g533;
      _xlamo = (mo + nodeo + nodeo - theta - theta).remainder(_twoPi);
      _xfact = mdot + _dmdt + 2 * (nodedot + _dnodt - _rptim) - no;
    } else {
      // Synchronous resonance.
      final double g200 = 1 + emsq * (-2.5 + 0.8125 * emsq);
      final double g310 = 1 + 2 * emsq;
      final double g300 = 1 + emsq * (-6 + 6.60937 * emsq);
      final double f220 = 0.75 * (1 + cosim) * (1 + cosim);
      final double f311 = 0.9375 * sinim * sinim * (1 + 3 * cosim) - 0.75 * (1 + cosim);
      double f330 = 1 + cosim;
      f330 = 1.875 * f330 * f330 * f330;
      final double del1 = 3 * nm * nm * aonv * aonv;
      _del2 = 2 * del1 * f220 * g200 * q22;
      _del3 = 3 * del1 * f330 * g300 * q33 * aonv;
      _del1 = del1 * f311 * g310 * q31 * aonv;
      final double xpidot = argpdot + nodedot;
      _xlamo = (mo + nodeo + argpo - theta).remainder(_twoPi);
      _xfact = mdot + xpidot - _rptim + _dmdt + _domdt + _dnodt - no;
    }
  }

  /// Secular Sun and Moon rates, and the resonance integrator. The integrator
  /// starts from the epoch on every call, so the answer does not depend on what
  /// was asked before.
  _Mean secular(
    double t, {
    required double em,
    required double argpm,
    required double inclm,
    required double mm,
    required double nodem,
    required double nm,
  }) {
    final double theta = (gsto + t * _rptim).remainder(_twoPi);
    final double e = em + _dedt * t;
    final double inclination = inclm + _didt * t;
    final double argument = argpm + _domdt * t;
    final double node = nodem + _dnodt * t;
    double anomaly = mm + _dmdt * t;
    if (irez == 0) return (em: e, argpm: argument, inclm: inclination, mm: anomaly, nodem: node, nm: nm);

    const double fasx2 = 0.13130908;
    const double fasx4 = 2.8843198;
    const double fasx6 = 0.37448087;
    const double g22 = 5.7686396;
    const double g32 = 0.95240898;
    const double g44 = 1.8014998;
    const double g52 = 1.0508330;
    const double g54 = 4.4108898;
    const double step = 720;
    const double step2 = 259200;

    final double delt = t > 0 ? step : -step;
    double atime = 0;
    double xni = no;
    double xli = _xlamo;
    double xndt;
    double xnddt;
    double xldot;
    while (true) {
      if (irez != 2) {
        xndt = _del1 * math.sin(xli - fasx2) +
            _del2 * math.sin(2 * (xli - fasx4)) +
            _del3 * math.sin(3 * (xli - fasx6));
        xldot = xni + _xfact;
        xnddt = _del1 * math.cos(xli - fasx2) +
            2 * _del2 * math.cos(2 * (xli - fasx4)) +
            3 * _del3 * math.cos(3 * (xli - fasx6));
        xnddt = xnddt * xldot;
      } else {
        final double xomi = argpo + argpdot * atime;
        final double x2omi = xomi + xomi;
        final double x2li = xli + xli;
        xndt = _d2201 * math.sin(x2omi + xli - g22) +
            _d2211 * math.sin(xli - g22) +
            _d3210 * math.sin(xomi + xli - g32) +
            _d3222 * math.sin(-xomi + xli - g32) +
            _d4410 * math.sin(x2omi + x2li - g44) +
            _d4422 * math.sin(x2li - g44) +
            _d5220 * math.sin(xomi + xli - g52) +
            _d5232 * math.sin(-xomi + xli - g52) +
            _d5421 * math.sin(xomi + x2li - g54) +
            _d5433 * math.sin(-xomi + x2li - g54);
        xldot = xni + _xfact;
        xnddt = _d2201 * math.cos(x2omi + xli - g22) +
            _d2211 * math.cos(xli - g22) +
            _d3210 * math.cos(xomi + xli - g32) +
            _d3222 * math.cos(-xomi + xli - g32) +
            _d5220 * math.cos(xomi + xli - g52) +
            _d5232 * math.cos(-xomi + xli - g52) +
            2 *
                (_d4410 * math.cos(x2omi + x2li - g44) +
                    _d4422 * math.cos(x2li - g44) +
                    _d5421 * math.cos(xomi + x2li - g54) +
                    _d5433 * math.cos(-xomi + x2li - g54));
        xnddt = xnddt * xldot;
      }
      if ((t - atime).abs() < step) break;
      xli = xli + xldot * delt + xndt * step2;
      xni = xni + xndt * delt + xnddt * step2;
      atime = atime + delt;
    }
    final double ft = t - atime;
    final double motion = xni + xndt * ft + xnddt * ft * ft * 0.5;
    final double xl = xli + xldot * ft + xndt * ft * ft * 0.5;
    anomaly = irez != 1 ? xl - 2 * node + 2 * theta : xl - node - argument + theta;
    return (em: e, argpm: argument, inclm: inclination, mm: anomaly, nodem: node, nm: no + (motion - no));
  }

  /// Sun and Moon periodics, with the Lyddane form below 0.2 rad inclination.
  /// In the result `em`, `inclm`, `nodem`, `argpm` and `mm` are the perturbed
  /// values and `nm` is unused.
  _Mean periodics(
    double t, {
    required double ep,
    required double inclp,
    required double nodep,
    required double argpp,
    required double mp,
  }) {
    double zm = _zmos + _zns * t;
    double zf = zm + 2 * _zes * math.sin(zm);
    double sinzf = math.sin(zf);
    double f2 = 0.5 * sinzf * sinzf - 0.25;
    double f3 = -0.5 * sinzf * math.cos(zf);
    final double ses = _se2 * f2 + _se3 * f3;
    final double sis = _si2 * f2 + _si3 * f3;
    final double sls = _sl2 * f2 + _sl3 * f3 + _sl4 * sinzf;
    final double sghs = _sgh2 * f2 + _sgh3 * f3 + _sgh4 * sinzf;
    final double shs = _sh2 * f2 + _sh3 * f3;
    zm = _zmol + _znl * t;
    zf = zm + 2 * _zel * math.sin(zm);
    sinzf = math.sin(zf);
    f2 = 0.5 * sinzf * sinzf - 0.25;
    f3 = -0.5 * sinzf * math.cos(zf);
    final double sel = _ee2 * f2 + _e3 * f3;
    final double sil = _xi2 * f2 + _xi3 * f3;
    final double sll = _xl2 * f2 + _xl3 * f3 + _xl4 * sinzf;
    final double sghl = _xgh2 * f2 + _xgh3 * f3 + _xgh4 * sinzf;
    final double shll = _xh2 * f2 + _xh3 * f3;
    final double pe = ses + sel;
    final double pinc = sis + sil;
    final double pl = sls + sll;
    double pgh = sghs + sghl;
    double ph = shs + shll;

    final double inclination = inclp + pinc;
    final double eccentricity = ep + pe;
    final double sinip = math.sin(inclination);
    final double cosip = math.cos(inclination);
    double node = nodep;
    double argument = argpp;
    double anomaly = mp;
    if (inclination >= 0.2) {
      ph = ph / sinip;
      pgh = pgh - cosip * ph;
      argument = argument + pgh;
      node = node + ph;
      anomaly = anomaly + pl;
    } else {
      final double sinop = math.sin(node);
      final double cosop = math.cos(node);
      double alfdp = sinip * sinop;
      double betdp = sinip * cosop;
      final double dalf = ph * cosop + pinc * cosip * sinop;
      final double dbet = -ph * sinop + pinc * cosip * cosop;
      alfdp = alfdp + dalf;
      betdp = betdp + dbet;
      node = node.remainder(_twoPi);
      // AFSPC compatible mode keeps the node positive.
      if (node < 0) node = node + _twoPi;
      double xls = anomaly + argument + cosip * node;
      final double dls = pl + pgh - pinc * node * sinip;
      xls = xls + dls;
      final double xnoh = node;
      node = math.atan2(alfdp, betdp);
      if (node < 0) node = node + _twoPi;
      if ((xnoh - node).abs() > math.pi) node = node < xnoh ? node + _twoPi : node - _twoPi;
      anomaly = anomaly + pl;
      argument = xls - anomaly - cosip * node;
    }
    return (em: eccentricity, argpm: argument, inclm: inclination, mm: anomaly, nodem: node, nm: 0);
  }
}

/// The terms one disturbing body contributes.
typedef _Body = ({
  double s1,
  double s2,
  double s3,
  double s4,
  double s5,
  double s6,
  double s7,
  double z1,
  double z2,
  double z3,
  double z11,
  double z12,
  double z13,
  double z21,
  double z22,
  double z23,
  double z31,
  double z32,
  double z33,
});
