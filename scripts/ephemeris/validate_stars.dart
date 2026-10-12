// Compares Astr's fixed-direction (star) path with the independent CSPICE
// star reference, with IERS UT1 and with the UT1 = UTC policy.
// dart run scripts/ephemeris/validate_stars.dart /tmp/astr-de442s.bsp test/fixtures/ephemeris/star_reference.json
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';

double separationArcsec(double alt1, double az1, double alt2, double az2) {
  double r(double d) => d * math.pi / 180;
  final double c = math.sin(r(alt1)) * math.sin(r(alt2)) + math.cos(r(alt1)) * math.cos(r(alt2)) * math.cos(r(az1 - az2));
  return math.acos(c.clamp(-1.0, 1.0)) * 180 / math.pi * 3600;
}

void main(List<String> args) {
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> fixture = jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final SpkType2 kernel = SpkType2(bytes);
  final Map<String, dynamic> ellipsoid = fixture['ellipsoid'] as Map<String, dynamic>;
  final Map<String, dynamic> limit = fixture['tolerance'] as Map<String, dynamic>;
  double maxReal = 0;
  double maxPolicy = 0;
  String worst = '';
  for (final dynamic item in fixture['cases'] as List<dynamic>) {
    final Map<String, dynamic> c = item as Map<String, dynamic>;
    final Map<String, dynamic> leap = c['utcTai'] as Map<String, dynamic>;
    final UtcTaiOffset offset = UtcTaiOffset(
        startUtc: DateTime.parse(leap['start'] as String), endUtc: DateTime.parse(leap['end'] as String),
        seconds: leap['seconds'] as int, source: 'naif0012.tls (fixture)');
    final ObservingSite site = ObservingSite(
      latitudeDegrees: (c['latitude'] as num).toDouble(),
      longitudeDegrees: (c['longitude'] as num).toDouble(),
      ellipsoidHeightMetres: (c['heightMetres'] as num).toDouble(),
      equatorialRadiusKm: (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
      flattening: (ellipsoid['flattening'] as num).toDouble(),
    );
    (double, double) at(double dut1) => TopocentricFrame(
            kernel: kernel, utc: DateTime.parse(c['utc'] as String), utcTaiOffset: offset,
            ut1MinusUtcSeconds: dut1, site: site)
        .direction((c['raDegrees'] as num).toDouble(), (c['decDegrees'] as num).toDouble());
    final double alt = (c['altitudeDegrees'] as num).toDouble();
    final double az = (c['azimuthDegrees'] as num).toDouble();
    final (double ar, double zr) = at((c['ut1MinusUtc'] as num).toDouble());
    final (double ap, double zp) = at(0);
    final double sReal = separationArcsec(ar, zr, alt, az);
    if (sReal > maxReal) {
      maxReal = sReal;
      worst = '${c['site']} ${c['utc']} ${c['star']}';
    }
    maxPolicy = math.max(maxPolicy, separationArcsec(ap, zp, alt, az));
  }
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': maxReal <= (limit['realUt1SeparationArcsec'] as num) && maxPolicy <= (limit['policyUt1SeparationArcsec'] as num),
    'cases': (fixture['cases'] as List<dynamic>).length,
    'maxSeparationRealUt1Arcsec': maxReal,
    'worstRealUt1': worst,
    'maxSeparationUt1EqualsUtcArcsec': maxPolicy,
    'scope': 'Independent CSPICE ITRF93 + stelab vs Astr fixed-direction path; catalogue positions as given',
  }));
}
