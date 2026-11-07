import 'dart:async';

import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final (int status, String body, ZoneFailureReason reason) row
      in <(int, String, ZoneFailureReason)>[
    // A 404 is implicit Zone 1 only with the Worker's own body for this cell;
    // every other 404 shape is a failure and never a dark site (T-vnt-01).
    (404, '', ZoneFailureReason.unavailable),
    (404, 'not json', ZoneFailureReason.unavailable),
    (404, '<html>captive portal</html>', ZoneFailureReason.unavailable),
    (404, '[]', ZoneFailureReason.unavailable),
    (404, '{"error":"Not Found"}', ZoneFailureReason.unavailable),
    (404, '{"error":"Zone unavailable","h3":"1"}', ZoneFailureReason.unavailable),
    (404, '{"reason":"missing_coverage"}', ZoneFailureReason.unavailable),
    (404, '{"reason":"missing_coverage","h3":"2"}', ZoneFailureReason.unavailable),
    (404, '{"reason":"other","h3":"1"}', ZoneFailureReason.unavailable),
    (
      200,
      '{"bortle":5,"ratio":2,"sqm":20,"implicit":true,"h3":"1"}',
      ZoneFailureReason.invalidResponse
    ),
    (
      200,
      '{"bortle":1,"ratio":0,"sqm":22,"implicit":true,"h3":"2"}',
      ZoneFailureReason.invalidResponse
    ),
    (429, '', ZoneFailureReason.rateLimited),
    (500, '', ZoneFailureReason.unavailable),
    (503, '', ZoneFailureReason.unavailable),
    (403, '', ZoneFailureReason.unavailable),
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
  for (final (String name, String body, int status) row in <(String, String, int)>[
    (
      'the redeployed 200 answer with implicit true',
      '{"bortle":1,"ratio":0,"sqm":22,"implicit":true,"h3":"1"}',
      200
    ),
    (
      'the deployed 404 answer with reason missing_coverage',
      '{"error":"Zone unavailable","reason":"missing_coverage","h3":"1"}',
      404
    ),
  ]) {
    test('an absent cell is implicit Zone 1 from ${row.$1}', () async {
      final RemoteZoneService service = RemoteZoneService(
          client: MockClient((_) async => http.Response(row.$2, row.$3)));
      addTearDown(service.dispose);
      final ZoneData? data = await service.getZoneData(BigInt.one);
      expect(data!.astrZone, 1);
      expect(data.ratio, 0);
      expect(data.sqm, 22.0);
      expect(data.isValid, isTrue);
      expect(data.fetchedAt, isNull);
    });
  }
  test('the 404 h3 is compared as lowercase hex of the requested cell', () async {
    final BigInt cell = BigInt.parse('882a100d63fffff', radix: 16);
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((_) async => http.Response(
            '{"reason":"missing_coverage","h3":"882a100d63fffff"}', 404)));
    addTearDown(service.dispose);
    expect((await service.getZoneData(cell))!.astrZone, 1);
  });
  test('a timeout is a timeout, never Zone 1', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10));
    addTearDown(service.dispose);
    await expectLater(
        service.getZoneData(BigInt.one),
        throwsA(isA<ZoneUnavailable>()
            .having((ZoneUnavailable e) => e.reason, 'reason', ZoneFailureReason.timeout)));
  });
  test('an offline or DNS failure is unavailable, never Zone 1', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((_) async => throw http.ClientException('Failed host lookup')));
    addTearDown(service.dispose);
    await expectLater(
        service.getZoneData(BigInt.one),
        throwsA(isA<ZoneUnavailable>()
            .having((ZoneUnavailable e) => e.reason, 'reason', ZoneFailureReason.unavailable)));
  });
  test('explicit valid Zone 1 remains data', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient((_) async =>
            http.Response('{"bortle":1,"ratio":0,"sqm":22,"h3":"1"}', 200)));
    addTearDown(service.dispose);
    expect((await service.getZoneData(BigInt.one))!.astrZone, 1);
  });
}
