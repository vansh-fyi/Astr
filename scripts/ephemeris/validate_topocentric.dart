// Compares Astr's topocentric chain with the independent CSPICE azlcpo
// reference: once with IERS UT1 - UTC, once with the UT1 = UTC policy.
// dart run scripts/ephemeris/validate_topocentric.dart /tmp/astr-de442s.bsp test/fixtures/ephemeris/topocentric_reference.json
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:crypto/crypto.dart';

/// Great-circle separation of two horizontal directions, arcseconds.
double separationArcsec(double alt1, double az1, double alt2, double az2) {
  double r(double d) => d * math.pi / 180;
  final double c = math.sin(r(alt1)) * math.sin(r(alt2)) + math.cos(r(alt1)) * math.cos(r(alt2)) * math.cos(r(az1 - az2));
  return math.acos(c.clamp(-1.0, 1.0)) * 180 / math.pi * 3600;
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: validate_topocentric.dart KERNEL FIXTURE');
    exit(64);
  }
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> fixture = jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final String kernelSha = ((fixture['sources'] as Map<String, dynamic>)['kernel'] as Map<String, dynamic>)['sha256'] as String;
  if (sha256.convert(bytes).toString() != kernelSha) {
    stderr.writeln('kernel hash mismatch');
    exit(65);
  }
  final SpkType2 kernel = SpkType2(bytes);
  final Map<String, dynamic> ellipsoid = fixture['ellipsoid'] as Map<String, dynamic>;
  final Map<String, dynamic> limit = fixture['tolerance'] as Map<String, dynamic>;
  double maxReal = 0;
  double maxPolicy = 0;
  double maxDistance = 0;
  String worstReal = '';
  String worstPolicy = '';
  for (final dynamic item in fixture['cases'] as List<dynamic>) {
    final Map<String, dynamic> c = item as Map<String, dynamic>;
    final Map<String, dynamic> leap = c['utcTai'] as Map<String, dynamic>;
    final UtcTaiOffset offset = UtcTaiOffset(
      startUtc: DateTime.parse(leap['start'] as String),
      endUtc: DateTime.parse(leap['end'] as String),
      seconds: leap['seconds'] as int,
      source: 'naif0012.tls (fixture)',
    );
    final ObservingSite site = ObservingSite(
      latitudeDegrees: (c['latitude'] as num).toDouble(),
      longitudeDegrees: (c['longitude'] as num).toDouble(),
      ellipsoidHeightMetres: (c['heightMetres'] as num).toDouble(),
      equatorialRadiusKm: (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
      flattening: (ellipsoid['flattening'] as num).toDouble(),
    );
    HorizontalPosition at(double dut1) => topocentricHorizontal(
        kernel: kernel, target: c['target'] as int, utc: DateTime.parse(c['utc'] as String),
        utcTaiOffset: offset, ut1MinusUtcSeconds: dut1, site: site);
    final double alt = (c['altitudeDegrees'] as num).toDouble();
    final double az = (c['azimuthDegrees'] as num).toDouble();
    final HorizontalPosition real = at((c['ut1MinusUtc'] as num).toDouble());
    final HorizontalPosition policy = at(0);
    final double sReal = separationArcsec(real.altitudeDegrees, real.azimuthDegrees, alt, az);
    final double sPolicy = separationArcsec(policy.altitudeDegrees, policy.azimuthDegrees, alt, az);
    final String label = '${c['site']} ${c['utc']} ${c['target']}';
    if (sReal > maxReal) {
      maxReal = sReal;
      worstReal = label;
    }
    if (sPolicy > maxPolicy) {
      maxPolicy = sPolicy;
      worstPolicy = label;
    }
    maxDistance = math.max(maxDistance, (real.distanceKm - (c['distanceKm'] as num)).abs());
  }
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': maxReal <= (limit['realUt1SeparationArcsec'] as num) &&
        maxPolicy <= (limit['policyUt1SeparationArcsec'] as num) &&
        maxDistance <= (limit['distanceKm'] as num),
    'cases': (fixture['cases'] as List<dynamic>).length,
    'maxSeparationRealUt1Arcsec': maxReal,
    'worstRealUt1': worstReal,
    'maxSeparationUt1EqualsUtcArcsec': maxPolicy,
    'worstUt1EqualsUtc': worstPolicy,
    'maxDistanceErrorKm': maxDistance,
    'scope': 'Independent CSPICE azlcpo (ITRF93, IAU 1976/1980 + EOP) vs Astr chain; geometric altitude, no refraction',
  }));
}
