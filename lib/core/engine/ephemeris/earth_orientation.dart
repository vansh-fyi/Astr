// Earth orientation for apparent topocentric positions, ported from ERFA 2.0.1
// (derived from the IAU SOFA library): eraNut00b, eraPfw06, eraObl06, eraFw2m,
// eraEra00, eraGmst06 and the rotation conventions of eraRx/eraRz.
//
// Copyright (C) 2013-2021, NumFOCUS Foundation. All rights reserved.
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the conditions of the ERFA BSD-3
// licence are met; the full notice is in NOTICE. This port is not SOFA and is
// not endorsed by the IAU or the SOFA Board.
//
// Model choices (docs/astronomy-replacement.md, Earth orientation policy):
// IAU 2006 precession (Fukushima-Williams angles) with IAU 2000B nutation;
// GAST = GMST(IAU 2006) + equation of the equinoxes without the complementary
// terms (at most 2.6 mas). Polar motion is omitted (under 0.5 arcsec). The
// caller supplies UT1; using UTC for it bounds the hour-angle error by 13.5 arcsec.
import 'dart:math' as math;

/// Arcseconds to radians.
const double _das2r = 4.848136811095359935899141e-6;
const double _turnas = 1296000;
const double _d2pi = 6.283185307179586476925287;
const double _dj00 = 2451545;
const double _djc = 36525;

/// A 3x3 rotation matrix, rows of columns, as ERFA's `double r[3][3]`.
typedef Matrix3 = List<List<double>>;

/// IAU 2000B luni-solar nutation terms: multipliers of l, l', F, D, Om, then
/// longitude sin, t*sin, cos and obliquity cos, t*cos, sin, in 0.1 microarcsec.
const List<List<num>> _nut00b = <List<num>>[
  <num>[0, 0, 0, 0, 1, -172064161.0, -174666.0, 33386.0, 92052331.0, 9086.0, 15377.0],
  <num>[0, 0, 2, -2, 2, -13170906.0, -1675.0, -13696.0, 5730336.0, -3015.0, -4587.0],
  <num>[0, 0, 2, 0, 2, -2276413.0, -234.0, 2796.0, 978459.0, -485.0, 1374.0],
  <num>[0, 0, 0, 0, 2, 2074554.0, 207.0, -698.0, -897492.0, 470.0, -291.0],
  <num>[0, 1, 0, 0, 0, 1475877.0, -3633.0, 11817.0, 73871.0, -184.0, -1924.0],
  <num>[0, 1, 2, -2, 2, -516821.0, 1226.0, -524.0, 224386.0, -677.0, -174.0],
  <num>[1, 0, 0, 0, 0, 711159.0, 73.0, -872.0, -6750.0, 0.0, 358.0],
  <num>[0, 0, 2, 0, 1, -387298.0, -367.0, 380.0, 200728.0, 18.0, 318.0],
  <num>[1, 0, 2, 0, 2, -301461.0, -36.0, 816.0, 129025.0, -63.0, 367.0],
  <num>[0, -1, 2, -2, 2, 215829.0, -494.0, 111.0, -95929.0, 299.0, 132.0],
  <num>[0, 0, 2, -2, 1, 128227.0, 137.0, 181.0, -68982.0, -9.0, 39.0],
  <num>[-1, 0, 2, 0, 2, 123457.0, 11.0, 19.0, -53311.0, 32.0, -4.0],
  <num>[-1, 0, 0, 2, 0, 156994.0, 10.0, -168.0, -1235.0, 0.0, 82.0],
  <num>[1, 0, 0, 0, 1, 63110.0, 63.0, 27.0, -33228.0, 0.0, -9.0],
  <num>[-1, 0, 0, 0, 1, -57976.0, -63.0, -189.0, 31429.0, 0.0, -75.0],
  <num>[-1, 0, 2, 2, 2, -59641.0, -11.0, 149.0, 25543.0, -11.0, 66.0],
  <num>[1, 0, 2, 0, 1, -51613.0, -42.0, 129.0, 26366.0, 0.0, 78.0],
  <num>[-2, 0, 2, 0, 1, 45893.0, 50.0, 31.0, -24236.0, -10.0, 20.0],
  <num>[0, 0, 0, 2, 0, 63384.0, 11.0, -150.0, -1220.0, 0.0, 29.0],
  <num>[0, 0, 2, 2, 2, -38571.0, -1.0, 158.0, 16452.0, -11.0, 68.0],
  <num>[0, -2, 2, -2, 2, 32481.0, 0.0, 0.0, -13870.0, 0.0, 0.0],
  <num>[-2, 0, 0, 2, 0, -47722.0, 0.0, -18.0, 477.0, 0.0, -25.0],
  <num>[2, 0, 2, 0, 2, -31046.0, -1.0, 131.0, 13238.0, -11.0, 59.0],
  <num>[1, 0, 2, -2, 2, 28593.0, 0.0, -1.0, -12338.0, 10.0, -3.0],
  <num>[-1, 0, 2, 0, 1, 20441.0, 21.0, 10.0, -10758.0, 0.0, -3.0],
  <num>[2, 0, 0, 0, 0, 29243.0, 0.0, -74.0, -609.0, 0.0, 13.0],
  <num>[0, 0, 2, 0, 0, 25887.0, 0.0, -66.0, -550.0, 0.0, 11.0],
  <num>[0, 1, 0, 0, 1, -14053.0, -25.0, 79.0, 8551.0, -2.0, -45.0],
  <num>[-1, 0, 0, 2, 1, 15164.0, 10.0, 11.0, -8001.0, 0.0, -1.0],
  <num>[0, 2, 2, -2, 2, -15794.0, 72.0, -16.0, 6850.0, -42.0, -5.0],
  <num>[0, 0, -2, 2, 0, 21783.0, 0.0, 13.0, -167.0, 0.0, 13.0],
  <num>[1, 0, 0, -2, 1, -12873.0, -10.0, -37.0, 6953.0, 0.0, -14.0],
  <num>[0, -1, 0, 0, 1, -12654.0, 11.0, 63.0, 6415.0, 0.0, 26.0],
  <num>[-1, 0, 2, 2, 1, -10204.0, 0.0, 25.0, 5222.0, 0.0, 15.0],
  <num>[0, 2, 0, 0, 0, 16707.0, -85.0, -10.0, 168.0, -1.0, 10.0],
  <num>[1, 0, 2, 2, 2, -7691.0, 0.0, 44.0, 3268.0, 0.0, 19.0],
  <num>[-2, 0, 2, 0, 0, -11024.0, 0.0, -14.0, 104.0, 0.0, 2.0],
  <num>[0, 1, 2, 0, 2, 7566.0, -21.0, -11.0, -3250.0, 0.0, -5.0],
  <num>[0, 0, 2, 2, 1, -6637.0, -11.0, 25.0, 3353.0, 0.0, 14.0],
  <num>[0, -1, 2, 0, 2, -7141.0, 21.0, 8.0, 3070.0, 0.0, 4.0],
  <num>[0, 0, 0, 2, 1, -6302.0, -11.0, 2.0, 3272.0, 0.0, 4.0],
  <num>[1, 0, 2, -2, 1, 5800.0, 10.0, 2.0, -3045.0, 0.0, -1.0],
  <num>[2, 0, 2, -2, 2, 6443.0, 0.0, -7.0, -2768.0, 0.0, -4.0],
  <num>[-2, 0, 0, 2, 1, -5774.0, -11.0, -15.0, 3041.0, 0.0, -5.0],
  <num>[2, 0, 2, 0, 1, -5350.0, 0.0, 21.0, 2695.0, 0.0, 12.0],
  <num>[0, -1, 2, -2, 1, -4752.0, -11.0, -3.0, 2719.0, 0.0, -3.0],
  <num>[0, 0, 0, -2, 1, -4940.0, -11.0, -21.0, 2720.0, 0.0, -9.0],
  <num>[-1, -1, 0, 2, 0, 7350.0, 0.0, -8.0, -51.0, 0.0, 4.0],
  <num>[2, 0, 0, -2, 1, 4065.0, 0.0, 6.0, -2206.0, 0.0, 1.0],
  <num>[1, 0, 0, 2, 0, 6579.0, 0.0, -24.0, -199.0, 0.0, 2.0],
  <num>[0, 1, 2, -2, 1, 3579.0, 0.0, 5.0, -1900.0, 0.0, 1.0],
  <num>[1, -1, 0, 0, 0, 4725.0, 0.0, -6.0, -41.0, 0.0, 3.0],
  <num>[-2, 0, 2, 0, 2, -3075.0, 0.0, -2.0, 1313.0, 0.0, -1.0],
  <num>[3, 0, 2, 0, 2, -2904.0, 0.0, 15.0, 1233.0, 0.0, 7.0],
  <num>[0, -1, 0, 2, 0, 4348.0, 0.0, -10.0, -81.0, 0.0, 2.0],
  <num>[1, -1, 2, 0, 2, -2878.0, 0.0, 8.0, 1232.0, 0.0, 4.0],
  <num>[0, 0, 0, 1, 0, -4230.0, 0.0, 5.0, -20.0, 0.0, -2.0],
  <num>[-1, -1, 2, 2, 2, -2819.0, 0.0, 7.0, 1207.0, 0.0, 3.0],
  <num>[-1, 0, 2, 0, 0, -4056.0, 0.0, 5.0, 40.0, 0.0, -2.0],
  <num>[0, -1, 2, 2, 2, -2647.0, 0.0, 11.0, 1129.0, 0.0, 5.0],
  <num>[-2, 0, 0, 0, 1, -2294.0, 0.0, -10.0, 1266.0, 0.0, -4.0],
  <num>[1, 1, 2, 0, 2, 2481.0, 0.0, -7.0, -1062.0, 0.0, -3.0],
  <num>[2, 0, 0, 0, 1, 2179.0, 0.0, -2.0, -1129.0, 0.0, -2.0],
  <num>[-1, 1, 0, 1, 0, 3276.0, 0.0, 1.0, -9.0, 0.0, 0.0],
  <num>[1, 1, 0, 0, 0, -3389.0, 0.0, 5.0, 35.0, 0.0, -2.0],
  <num>[1, 0, 2, 0, 0, 3339.0, 0.0, -13.0, -107.0, 0.0, 1.0],
  <num>[-1, 0, 2, -2, 1, -1987.0, 0.0, -6.0, 1073.0, 0.0, -2.0],
  <num>[1, 0, 0, 0, 2, -1981.0, 0.0, 0.0, 854.0, 0.0, 0.0],
  <num>[-1, 0, 0, 1, 0, 4026.0, 0.0, -353.0, -553.0, 0.0, -139.0],
  <num>[0, 0, 2, 1, 2, 1660.0, 0.0, -5.0, -710.0, 0.0, -2.0],
  <num>[-1, 0, 2, 4, 2, -1521.0, 0.0, 9.0, 647.0, 0.0, 4.0],
  <num>[-1, 1, 0, 1, 1, 1314.0, 0.0, 0.0, -700.0, 0.0, 0.0],
  <num>[0, -2, 2, -2, 1, -1283.0, 0.0, 0.0, 672.0, 0.0, 0.0],
  <num>[1, 0, 2, 2, 1, -1331.0, 0.0, 8.0, 663.0, 0.0, 4.0],
  <num>[-2, 0, 2, 2, 2, 1383.0, 0.0, -2.0, -594.0, 0.0, -2.0],
  <num>[-1, 0, 0, 0, 2, 1405.0, 0.0, 4.0, -610.0, 0.0, 2.0],
  <num>[1, 1, 2, -2, 2, 1290.0, 0.0, 0.0, -556.0, 0.0, 0.0],
];

double _fmod(double a, double b) => a - b * (a / b).truncateToDouble();

double _anp(double a) {
  final double w = _fmod(a, _d2pi);
  return w < 0 ? w + _d2pi : w;
}

/// Julian centuries of TT since J2000 from a two-part Julian date.
double _centuries(double date1, double date2) => ((date1 - _dj00) + date2) / _djc;

/// Nutation in longitude and obliquity, radians (IAU 2000B, eraNut00b).
(double, double) nutation2000B(double date1, double date2) {
  final double t = _centuries(date1, date2);
  final double el = _fmod(485868.249036 + 1717915923.2178 * t, _turnas) * _das2r;
  final double elp = _fmod(1287104.79305 + 129596581.0481 * t, _turnas) * _das2r;
  final double f = _fmod(335779.526232 + 1739527262.8478 * t, _turnas) * _das2r;
  final double d = _fmod(1072260.70369 + 1602961601.2090 * t, _turnas) * _das2r;
  final double om = _fmod(450160.398036 + -6962890.5431 * t, _turnas) * _das2r;
  double dp = 0;
  double de = 0;
  for (int i = _nut00b.length - 1; i >= 0; i--) {
    final List<num> x = _nut00b[i];
    final double arg = _fmod(x[0] * el + x[1] * elp + x[2] * f + x[3] * d + x[4] * om, _d2pi);
    final double s = math.sin(arg);
    final double c = math.cos(arg);
    dp += (x[5] + x[6] * t) * s + x[7] * c;
    de += (x[8] + x[9] * t) * c + x[10] * s;
  }
  const double u2r = _das2r / 1e7;
  const double dpplan = -0.135 * _das2r / 1e3;
  const double deplan = 0.388 * _das2r / 1e3;
  return (dp * u2r + dpplan, de * u2r + deplan);
}

/// Mean obliquity of the ecliptic, radians (IAU 2006, eraObl06).
double meanObliquity2006(double date1, double date2) {
  final double t = _centuries(date1, date2);
  return (84381.406 +
          (-46.836769 + (-0.0001831 + (0.00200340 + (-0.000000576 + (-0.0000000434) * t) * t) * t) * t) * t) *
      _das2r;
}

/// Bias-precession Fukushima-Williams angles gamb, phib, psib and the mean
/// obliquity, radians (IAU 2006, eraPfw06).
(double, double, double, double) precessionAngles2006(double date1, double date2) {
  final double t = _centuries(date1, date2);
  final double gamb = (-0.052928 +
          (10.556378 + (0.4932044 + (-0.00031238 + (-0.000002788 + 0.0000000260 * t) * t) * t) * t) * t) *
      _das2r;
  final double phib = (84381.412819 +
          (-46.811016 + (0.0511268 + (0.00053289 + (-0.000000440 + (-0.0000000176) * t) * t) * t) * t) * t) *
      _das2r;
  final double psib = (-0.041775 +
          (5038.481484 + (1.5584175 + (-0.00018522 + (-0.000026452 + (-0.0000000148) * t) * t) * t) * t) * t) *
      _das2r;
  return (gamb, phib, psib, meanObliquity2006(date1, date2));
}

Matrix3 _identity() => <List<double>>[
      <double>[1, 0, 0],
      <double>[0, 1, 0],
      <double>[0, 0, 1],
    ];

/// r = Rz(psi) r, as eraRz.
void _rz(double psi, Matrix3 r) {
  final double s = math.sin(psi);
  final double c = math.cos(psi);
  for (int j = 0; j < 3; j++) {
    final double a0 = c * r[0][j] + s * r[1][j];
    final double a1 = -s * r[0][j] + c * r[1][j];
    r[0][j] = a0;
    r[1][j] = a1;
  }
}

/// r = Rx(phi) r, as eraRx.
void _rx(double phi, Matrix3 r) {
  final double s = math.sin(phi);
  final double c = math.cos(phi);
  for (int j = 0; j < 3; j++) {
    final double a1 = c * r[1][j] + s * r[2][j];
    final double a2 = -s * r[1][j] + c * r[2][j];
    r[1][j] = a1;
    r[2][j] = a2;
  }
}

/// Rotation from Fukushima-Williams angles (eraFw2m).
Matrix3 fukushimaWilliamsMatrix(double gamb, double phib, double psi, double eps) {
  final Matrix3 r = _identity();
  _rz(gamb, r);
  _rx(phib, r);
  _rz(-psi, r);
  _rx(-eps, r);
  return r;
}

/// Bias-precession-nutation matrix, GCRS to true equator and equinox of date,
/// for a two-part TT Julian date (IAU 2006 precession, IAU 2000B nutation).
Matrix3 precessionNutationMatrix(double tt1, double tt2) {
  final (double gamb, double phib, double psib, double epsa) = precessionAngles2006(tt1, tt2);
  final (double dpsi, double deps) = nutation2000B(tt1, tt2);
  return fukushimaWilliamsMatrix(gamb, phib, psib + dpsi, epsa + deps);
}

/// Earth rotation angle, radians, for a two-part UT1 Julian date (eraEra00).
double earthRotationAngle(double ut1a, double ut1b) {
  final double d1 = ut1a < ut1b ? ut1a : ut1b;
  final double d2 = ut1a < ut1b ? ut1b : ut1a;
  final double t = d1 + (d2 - _dj00);
  final double f = _fmod(d1, 1) + _fmod(d2, 1);
  return _anp(_d2pi * (f + 0.7790572732640 + 0.00273781191135448 * t));
}

/// Greenwich mean sidereal time, radians (IAU 2006, eraGmst06).
double greenwichMeanSiderealTime2006(double uta, double utb, double tta, double ttb) {
  final double t = _centuries(tta, ttb);
  return _anp(earthRotationAngle(uta, utb) +
      (0.014506 +
              (4612.156534 + (1.3915817 + (-0.00000044 + (-0.000029956 + (-0.0000000368) * t) * t) * t) * t) * t) *
          _das2r);
}

/// Greenwich apparent sidereal time, radians: GMST plus the equation of the
/// equinoxes from IAU 2000B nutation, without the complementary terms.
double greenwichApparentSiderealTime(double uta, double utb, double tta, double ttb) {
  final (double dpsi, double _) = nutation2000B(tta, ttb);
  final (double _, double _, double _, double epsa) = precessionAngles2006(tta, ttb);
  return _anp(greenwichMeanSiderealTime2006(uta, utb, tta, ttb) + dpsi * math.cos(epsa));
}

/// Celestial (GCRS) to terrestrial rotation without polar motion:
/// Rz(GAST) times the bias-precession-nutation matrix (equinox based).
Matrix3 celestialToTerrestrial(double uta, double utb, double tta, double ttb) {
  final Matrix3 r = precessionNutationMatrix(tta, ttb);
  _rz(greenwichApparentSiderealTime(uta, utb, tta, ttb), r);
  return r;
}
