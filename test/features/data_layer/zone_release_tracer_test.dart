import 'dart:convert';
import 'dart:io';

import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final Map<String, dynamic> fixture = jsonDecode(
    File('test/fixtures/zone_release/v2_found.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final BigInt h3 = BigInt.parse(fixture['h3'] as String, radix: 16);

  test('schema-2 tracer parses the Worker answer with its release identity',
      () async {
    final RemoteZoneService service =
        RemoteZoneService(client: MockClient((http.Request request) async {
      expect(request.url.path, '/zone/${fixture['h3']}');
      expect(request.url.queryParameters,
          <String, String>{'schema': '2', 'release': 'zr-test-1'});
      return http.Response(jsonEncode(fixture), 200);
    }));
    addTearDown(service.dispose);

    final ZoneData data =
        await service.getReleaseZone(h3, release: 'zr-test-1');
    expect(data.astrZone, fixture['zone']);
    expect(data.ratio, fixture['radiance']);
    expect(data.r, fixture['r']);
    expect(data.sqm, fixture['sqm']);
    expect(data.release?.id, 'zr-test-1');
    expect(data.release?.modelVersion, fixture['modelVersion']);
    expect(data.release?.schemaVersion, 2);
    expect(data.copyWith(isStale: true).release, data.release);
  });

  test('schema-2 tracer rejects a different release', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((http.Request _) async => http.Response(
            jsonEncode(<String, dynamic>{...fixture, 'release': 'zr-other'}),
            200)));
    addTearDown(service.dispose);
    await expectLater(
      service.getReleaseZone(h3, release: 'zr-test-1'),
      throwsA(isA<ZoneUnavailable>().having(
        (ZoneUnavailable error) => error.reason,
        'reason',
        ZoneFailureReason.invalidResponse,
      )),
    );
  });
}
