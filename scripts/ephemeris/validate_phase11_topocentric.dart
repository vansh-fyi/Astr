import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:crypto/crypto.dart';

import 'validate_topocentric.dart' show separationArcsec;

const String kernelSha256 =
    '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';

double positionErrorArcsec(
  Map<String, dynamic> reference,
  double altitude,
  double azimuth,
) =>
    separationArcsec(
      altitude,
      azimuth,
      (reference['altitudeDegrees'] as num).toDouble(),
      (reference['azimuthDegrees'] as num).toDouble(),
    );

void main(List<String> args) {
  if (args.length != 2) {
    throw ArgumentError(
        'Usage: validate_phase11_topocentric.dart KERNEL FIXTURE');
  }
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> fixture =
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> source = (fixture['sources']
      as Map<String, dynamic>)['kernel'] as Map<String, dynamic>;
  if (source['sha256'] != kernelSha256 ||
      bytes.length != source['bytes'] ||
      sha256.convert(bytes).toString() != kernelSha256) {
    throw StateError('Kernel differs from the bundled DE442s reference');
  }
  final SpkType2 kernel = SpkType2.view(ByteData.sublistView(bytes));
  final Map<String, dynamic> ellipsoid =
      fixture['ellipsoid'] as Map<String, dynamic>;
  final Map<String, dynamic> limits =
      fixture['tolerance'] as Map<String, dynamic>;
  final List<dynamic> rows = fixture['cases'] as List<dynamic>;
  if (rows.isEmpty) throw StateError('No position reference cases');
  double maxAngle = 0;
  double maxDistance = 0;
  for (final dynamic item in rows) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    final DateTime utc = DateTime.parse(row['utc'] as String);
    final ({UtcTaiOffset offset, bool verified}) leap = LeapSeconds.at(utc);
    if (!leap.verified) {
      throw StateError('Fixture UTC offset is unverified at $utc');
    }
    final HorizontalPosition actual = topocentricHorizontal(
      kernel: kernel,
      target: row['target'] as int,
      utc: utc,
      utcTaiOffset: leap.offset,
      ut1MinusUtcSeconds: 0,
      site: ObservingSite(
        latitudeDegrees: (row['latitude'] as num).toDouble(),
        longitudeDegrees: (row['longitude'] as num).toDouble(),
        ellipsoidHeightMetres: (row['heightMetres'] as num).toDouble(),
        equatorialRadiusKm: (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
        flattening: (ellipsoid['flattening'] as num).toDouble(),
      ),
    );
    maxAngle = math.max(
        maxAngle,
        positionErrorArcsec(
            row, actual.altitudeDegrees, actual.azimuthDegrees));
    maxDistance = math.max(
        maxDistance, (actual.distanceKm - (row['distanceKm'] as num)).abs());
  }
  final bool passed = maxAngle <= (limits['utcVerifiedHeightArcsec'] as num);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': passed,
    'cases': rows.length,
    'maxUtcVerifiedHeightArcsec': maxAngle,
    'maxUtcVerifiedHeightDistanceKm': maxDistance,
  }));
  if (!passed) exitCode = 1;
}
