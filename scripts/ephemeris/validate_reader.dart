import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:crypto/crypto.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln(
        'Usage: dart run scripts/ephemeris/validate_reader.dart KERNEL REFERENCE_JSON');
    exitCode = 64;
    return;
  }
  final Map<String, dynamic> fixture =
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> kernel = fixture['kernel'] as Map<String, dynamic>;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  if (bytes.length != kernel['bytes'] ||
      sha256.convert(bytes).toString() != kernel['sha256']) {
    throw StateError('Kernel does not match pinned reference');
  }
  final Stopwatch load = Stopwatch()..start();
  final SpkType2 reader = SpkType2(bytes);
  load.stop();
  if (jsonEncode(reader.inventory) != jsonEncode(fixture['segments'])) {
    // Compare maps independent of JSON key ordering.
    final List<dynamic> expected = fixture['segments'] as List<dynamic>;
    if (reader.inventory.length != expected.length) {
      throw StateError('Segment count differs');
    }
    for (int i = 0; i < expected.length; i++) {
      for (final MapEntry<String, dynamic> field
          in (expected[i] as Map<String, dynamic>).entries) {
        if (reader.inventory[i][field.key] != field.value) {
          throw StateError('Segment descriptor differs');
        }
      }
    }
  }
  final Map<String, dynamic> limits =
      fixture['readerTolerance'] as Map<String, dynamic>;
  double maxPosition = 0;
  double maxVelocity = 0;
  final Stopwatch evaluation = Stopwatch()..start();
  final List<dynamic> vectors = fixture['vectors'] as List<dynamic>;
  for (final dynamic item in vectors) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    final List<double> actual = reader.state(row['target'] as int,
        row['observer'] as int, (row['tdbSeconds'] as num).toDouble());
    final List<dynamic> expected = row['state'] as List<dynamic>;
    for (int i = 0; i < 6; i++) {
      final double delta = (actual[i] - (expected[i] as num)).abs();
      if (i < 3) {
        maxPosition = math.max(maxPosition, delta);
      } else {
        maxVelocity = math.max(maxVelocity, delta);
      }
    }
  }
  evaluation.stop();
  for (final dynamic target
      in fixture['unsupportedBodyCentres'] as List<dynamic>) {
    bool rejected = false;
    try {
      reader.state(target as int, 399, 0);
    } on SpkCoverageException {
      rejected = true;
    }
    if (!rejected) {
      throw StateError('Unsupported centre silently substituted: $target');
    }
  }
  final bool passed = maxPosition <= (limits['positionKm'] as num) &&
      maxVelocity <= (limits['velocityKmPerSecond'] as num);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': passed,
    'kernelSha256': kernel['sha256'] as String,
    'vectors': vectors.length,
    'segments': reader.inventory.length,
    'maxComponentErrorKm': maxPosition,
    'maxVelocityComponentErrorKmPerSecond': maxVelocity,
    'loadMicroseconds': load.elapsedMicroseconds,
    'evaluationMicroseconds': evaluation.elapsedMicroseconds,
    'processRssBytes': ProcessInfo.currentRss,
    'dart': Platform.version,
    'platform': Platform.operatingSystem,
    'scope':
        'Geometric J2000 vectors at TDB instants; not apparent observer/event accuracy',
  }));
  if (!passed) exitCode = 1;
}
