import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final (int status, String body, ZoneFailureReason reason) row
      in <(int, String, ZoneFailureReason)>[
    (404, '', ZoneFailureReason.missingCoverage),
    (
      200,
      '{"bortle":1,"ratio":0,"sqm":22,"implicit":true,"h3":"1"}',
      ZoneFailureReason.missingCoverage
    ),
    (429, '', ZoneFailureReason.rateLimited),
    (503, '', ZoneFailureReason.unavailable),
    (200, 'broken', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":1,"ratio":0,"sqm":22}', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":1,"ratio":0,"sqm":22,"h3":"2"}', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":10,"ratio":0,"sqm":22,"h3":"1"}', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":1,"ratio":-1,"sqm":22,"h3":"1"}', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":1,"ratio":0,"sqm":0,"h3":"1"}', ZoneFailureReason.invalidResponse),
    (
      200,
      '{"bortle":1.5,"ratio":0,"sqm":22,"h3":"1"}',
      ZoneFailureReason.invalidResponse
    ),
    (200, '{"bortle":1,"sqm":22,"h3":"1"}', ZoneFailureReason.invalidResponse),
    (200, '{"bortle":0,"ratio":0,"sqm":22,"h3":"1"}', ZoneFailureReason.invalidResponse),
  ]) {
    test('rejects ${row.$1} ${row.$2} as ${row.$3.name}', () async {
      final RemoteZoneService service = RemoteZoneService(
          client: MockClient((_) async => http.Response(row.$2, row.$1)));
      addTearDown(service.dispose);
      await expectLater(
          service.getZoneData(BigInt.one),
          throwsA(isA<ZoneUnavailable>()
              .having((ZoneUnavailable e) => e.reason, 'reason', row.$3)));
    });
  }
  test('explicit valid Zone 1 remains data', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((_) async =>
            http.Response('{"bortle":1,"ratio":0,"sqm":22,"h3":"1"}', 200)));
    addTearDown(service.dispose);
    expect((await service.getZoneData(BigInt.one))!.astrZone, 1);
  });
}
