import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/light_time.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:crypto/crypto.dart';

void main(List<String> args) {
  if (args.length != 2) {
    throw ArgumentError(
        'Usage: validate_light_time.dart KERNEL LAYER_REFERENCE');
  }
  final Map<String, dynamic> fixture =
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> sources =
      fixture['sources'] as Map<String, dynamic>;
  if (sha256.convert(bytes).toString() != sources['kernelSha256']) {
    throw StateError('Kernel differs from pinned reference');
  }
  final SpkType2 kernel = SpkType2(bytes);
  double maxPosition = 0;
  double maxDelay = 0;
  final List<dynamic> rows = fixture['receptionPositions'] as List<dynamic>;
  for (final dynamic item in rows) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    final ReceptionPosition actual = lightTimeCorrectedPosition(
        kernel: kernel,
        target: row['target'] as int,
        observer: row['observer'] as int,
        receptionTdbSeconds: (row['receptionTdbSeconds'] as num).toDouble());
    final List<dynamic> expected = row['j2000Km'] as List<dynamic>;
    for (int i = 0; i < 3; i++) {
      maxPosition = math.max(
          maxPosition, (actual.j2000Km[i] - (expected[i] as num)).abs());
    }
    maxDelay = math.max(maxDelay,
        (actual.lightTimeSeconds - (row['lightTimeSeconds'] as num)).abs());
  }
  // A reception instant on the first coverage boundary still needs earlier
  // target data. It must fail rather than clamp emission time into coverage.
  bool boundaryRejected = false;
  try {
    lightTimeCorrectedPosition(
        kernel: kernel,
        target: 10,
        observer: 399,
        receptionTdbSeconds: -4734072000);
  } on SpkCoverageException {
    boundaryRejected = true;
  }
  final Map<String, dynamic> limits =
      fixture['tolerance'] as Map<String, dynamic>;
  final bool passed = boundaryRejected &&
      maxPosition <= (limits['receptionPositionKm'] as num) &&
      maxDelay <= (limits['lightTimeSeconds'] as num);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': passed,
    'vectors': rows.length,
    'maxComponentErrorKm': maxPosition,
    'maxLightTimeErrorSeconds': maxDelay,
    'emissionOutsideCoverageRejected': boundaryRejected,
    'scope':
        'Reception CN geometric light time only; not stellar aberration or apparent sky',
  }));
  if (!passed) exitCode = 1;
}
