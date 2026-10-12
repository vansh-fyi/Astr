// The bundled DE442s asset is the pinned file, loads in place, and gives the
// same states as the 600-vector CSPICE reader reference.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the asset is the pinned, unmodified DE442s', () async {
    final ByteData data = await rootBundle.load(BundledKernel.asset);
    expect(data.lengthInBytes, BundledKernel.bytes);
    expect(sha256.convert(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)).toString(),
        BundledKernel.sha256);
  });

  test('it loads in place with its 14 segments', () async {
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    expect(kernel.inventory, hasLength(14));
  });

  test('its states match the CSPICE reader reference', () async {
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    final Map<String, dynamic> fixture = jsonDecode(
        File('test/fixtures/ephemeris/de442s_reference.json').readAsStringSync()) as Map<String, dynamic>;
    final List<dynamic> vectors = fixture['vectors'] as List<dynamic>;
    final Map<String, dynamic> tolerance = fixture['readerTolerance'] as Map<String, dynamic>;
    for (final dynamic item in vectors) {
      final Map<String, dynamic> v = item as Map<String, dynamic>;
      final List<double> state =
          kernel.state(v['target'] as int, v['observer'] as int, (v['tdbSeconds'] as num).toDouble());
      final List<dynamic> want = v['state'] as List<dynamic>;
      for (int i = 0; i < 6; i++) {
        expect(state[i], closeTo((want[i] as num).toDouble(),
            ((i < 3 ? tolerance['positionKm'] : tolerance['velocityKmPerSecond']) as num).toDouble()));
      }
    }
  });
}
