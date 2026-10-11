import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/spk_type2.dart';

@JS('kernelBuffer')
external JSArrayBuffer get kernelBuffer;
@JS('referenceJson')
external JSString get referenceJson;
@JS('report')
external void report(JSString message);

// Host supplies the pinned kernel bytes and fixture. No browser or Node APIs
// enter the reader; this checks dart2js/V8 portability, not browser UI or WASM.
void main() {
  final Map<String, dynamic> fixture =
      jsonDecode(referenceJson.toDart) as Map<String, dynamic>;
  final SpkType2 reader = SpkType2(kernelBuffer.toDart.asUint8List());
  double position = 0;
  double velocity = 0;
  final List<dynamic> vectors = fixture['vectors'] as List<dynamic>;
  for (final dynamic item in vectors) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    final List<double> actual = reader.state(row['target'] as int,
        row['observer'] as int, (row['tdbSeconds'] as num).toDouble());
    final List<dynamic> expected = row['state'] as List<dynamic>;
    for (int i = 0; i < 6; i++) {
      final double delta = (actual[i] - (expected[i] as num)).abs();
      if (i < 3) {
        position = math.max(position, delta);
      } else {
        velocity = math.max(velocity, delta);
      }
    }
  }
  final Map<String, dynamic> limits =
      fixture['readerTolerance'] as Map<String, dynamic>;
  final bool passed = position <= (limits['positionKm'] as num) &&
      velocity <= (limits['velocityKmPerSecond'] as num);
  report(jsonEncode(<String, Object>{
    'passed': passed,
    'vectors': vectors.length,
    'maxComponentErrorKm': position,
    'maxVelocityComponentErrorKmPerSecond': velocity,
    'scope': 'dart2js/V8 geometric reader only; browser and WASM not qualified',
  }).toJS);
  if (!passed) throw StateError('JavaScript reader parity failed');
}
