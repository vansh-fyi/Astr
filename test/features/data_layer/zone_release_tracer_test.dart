import 'dart:convert';
import 'dart:io';

import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_release.dart';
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

  test('Dart model profiles agree with the release contract', () {
    final Map<String, dynamic> contract = jsonDecode(
      File('docs/data/zones/schema-2-contract.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final Map<String, dynamic> models =
        contract['models'] as Map<String, dynamic>;
    expect(ZoneRelease.supportedModels, models.keys.toSet());
    for (final MapEntry<String, dynamic> entry in models.entries) {
      final Map<String, dynamic> profile = entry.value as Map<String, dynamic>;
      final ZoneRelease release = ZoneRelease(
        id: 'test-release',
        schemaVersion: 2,
        modelVersion: entry.key,
      );
      expect(release.edges, profile['edges']);
      expect(release.implicitUpperBound, profile['implicitUpperBound']);
      expect(release.maxZone, profile['maxZone']);
      expect(release.hasStoredRatio, profile['encodingVersion'] == 2);
      for (int i = 0; i < release.edges.length; i++) {
        expect(release.zoneForSerializedRatio(release.edges[i]), i + 2);
      }
    }
  });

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
    expect(data.radiance, fixture['radiance']);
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

  test(
      'implicit darkness uses the resolved profile and keeps the ratio unknown',
      () async {
    for (final String model in <String>[
      'astr-zone-calibrated-1',
      'astr-zone-calibrated-10-1'
    ]) {
      final double bound = model == 'astr-zone-calibrated-10-1' ? .08 : .32;
      final Map<String, dynamic> payload = <String, dynamic>{
        ...fixture,
        'modelVersion': model,
        'zone': 1,
        'implicit': true,
        'r': null,
        'radiance': null,
        'sqm': null,
        'rUpperBound': bound,
      };
      final RemoteZoneService service = RemoteZoneService(
        client: MockClient(
            (http.Request _) async => http.Response(jsonEncode(payload), 200)),
      );
      addTearDown(service.dispose);
      final ZoneData result = await service.getReleaseZone(h3);
      expect(result.r, isNull);
      expect(result.rUpperBound, bound);
      expect(result.isValid, isTrue);
      payload['rUpperBound'] = .16;
      await expectLater(
        service.getReleaseZone(h3),
        throwsA(isA<ZoneUnavailable>().having(
          (ZoneUnavailable failure) => failure.reason,
          'reason',
          ZoneFailureReason.invalidResponse,
        )),
      );
    }
  });

  test('outside coverage never becomes an implicit zone', () async {
    final RemoteZoneService service = RemoteZoneService(
        client: MockClient(
      (http.Request _) async => http.Response(
          jsonEncode(<String, dynamic>{
            ...fixture,
            'coverage': 'outside',
            'zone': null,
            'r': null,
            'radiance': null,
            'sqm': null,
          }),
          200),
    ));
    addTearDown(service.dispose);
    await expectLater(
      service.getReleaseZone(h3),
      throwsA(isA<ZoneUnavailable>().having(
        (ZoneUnavailable failure) => failure.reason,
        'reason',
        ZoneFailureReason.outsideCoverage,
      )),
    );
  });
}
