// Input guards for the topocentric chain. Its accuracy is checked against the
// independent CSPICE reference by scripts/ephemeris/validate_topocentric.dart,
// which needs the pinned kernel outside git (see scripts/ephemeris/README.md).
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:flutter_test/flutter_test.dart';

import 'spk_type2_test.dart' show kernel;

void main() {
  final UtcTaiOffset offset = UtcTaiOffset(
      startUtc: DateTime.utc(2017), endUtc: DateTime.utc(2027), seconds: 37, source: 'naif0012.tls');
  const ObservingSite greenwich = ObservingSite(
      latitudeDegrees: 51.4779, longitudeDegrees: 0, ellipsoidHeightMetres: 46,
      equatorialRadiusKm: 6378.137, flattening: 1 / 298.257223563);

  test('UT1 - UTC outside 0.9 s is rejected, never clamped', () {
    for (final double dut1 in <double>[0.95, -1, double.nan]) {
      expect(
          () => topocentricHorizontal(kernel: SpkType2(kernel()), target: 10, utc: DateTime.utc(2023, 12),
              utcTaiOffset: offset, ut1MinusUtcSeconds: dut1, site: greenwich),
          throwsArgumentError);
    }
  });

  test('a body missing from the kernel fails instead of being substituted', () {
    expect(
        () => topocentricHorizontal(kernel: SpkType2(kernel()), target: 301, utc: DateTime.utc(2023, 12),
            utcTaiOffset: offset, ut1MinusUtcSeconds: 0, site: greenwich),
        throwsA(anything));
  });

  test('the committed reference declares its sources, tolerances and cases', () {
    final Map<String, dynamic> fixture = jsonDecode(
        File('test/fixtures/ephemeris/topocentric_reference.json').readAsStringSync()) as Map<String, dynamic>;
    expect((fixture['sources'] as Map<String, dynamic>).keys, containsAll(<String>['kernel', 'lsk', 'pck', 'eop', 'finals']));
    expect((fixture['tolerance'] as Map<String, dynamic>)['realUt1SeparationArcsec'], 1.0);
    expect((fixture['cases'] as List<dynamic>).length, 180);
  });
}
