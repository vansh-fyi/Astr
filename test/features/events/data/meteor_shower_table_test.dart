// What this tests: the meteor shower table loader (Phase 19 plan 22; owner decision D-03-SOURCE: not cleared).
// The table is validated whole, and one violation rejects the file. The values come from the synthetic fixture
// test/fixtures/events/meteor_showers_test_table.json (invented names and numbers, never bundled): no real
// shower value is used anywhere, and nothing here was compared with a source.
//
// It also ties the shipped flag to the asset: `kMeteorShowersShipped` must equal whether the asset exists and,
// when it does, the asset must be listed in pubspec.yaml, parse, and not be the synthetic table.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/events/data/finders/meteor_shower_finder.dart';
import 'package:astr/features/events/data/meteor_shower_table.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _fixturePath = 'test/fixtures/events/meteor_showers_test_table.json';

Map<String, dynamic> _fixture() => jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;

/// The fixture after [edit] changed it, as JSON text.
String _edited(void Function(Map<String, dynamic> root) edit) {
  final Map<String, dynamic> root = _fixture();
  edit(root);
  return jsonEncode(root);
}

Map<String, dynamic> _shower(Map<String, dynamic> root, int index) =>
    (root['showers'] as List<dynamic>)[index] as Map<String, dynamic>;

Matcher _rejected([String? containing]) =>
    throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains(containing ?? '')));

class _MemoryBundle extends CachingAssetBundle {
  _MemoryBundle(this._files);

  final Map<String, Uint8List> _files;
  int loads = 0;

  @override
  Future<ByteData> load(String key) async {
    loads++;
    final Uint8List? bytes = _files[key];
    if (bytes == null) throw FlutterError('Unable to load asset: $key');
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MeteorShowerTable.parse', () {
    test('a valid table reads every field', () {
      final MeteorShowerTable table = MeteorShowerTable.parse(File(_fixturePath).readAsStringSync());
      expect(table.showers.map((MeteorShower s) => s.code), <String>['XTA', 'XTB', 'XTC']);
      expect(table.provenance.synthetic, isTrue);
      expect(table.provenance.equinoxConvention, kMeteorEquinoxApparentOfDate);
      final MeteorShower b = table.showers[1];
      expect(b.name, 'Test Shower B');
      expect(b.activityStart, const MeteorMonthDay(12, 28));
      expect(b.activityEnd, const MeteorMonthDay(1, 12));
      expect(b.peakSolarLongitudeDegrees, 283.5);
      expect(b.radiantRaDegrees, 230);
      expect(b.radiantDecDegrees, 50);
      expect(b.zenithalHourlyRate, 80);
      expect(b.populationIndex, isNull);
      expect(table.showers[0].populationIndex, 2.0);
    });

    test('the parsed list cannot be changed', () {
      final MeteorShowerTable table = MeteorShowerTable.parse(File(_fixturePath).readAsStringSync());
      expect(table.showers.removeLast, throwsUnsupportedError);
    });

    test('a table of zero showers is valid', () {
      final MeteorShowerTable table = MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r['showers'] = <Object>[]));
      expect(table.showers, isEmpty);
    });

    test('an oversized file is rejected', () {
      final String padded = _edited((Map<String, dynamic> r) =>
          (r['provenance'] as Map<String, dynamic>)['source'] = 'x' * 70000);
      expect(utf8.encode(padded).length, greaterThan(kMeteorShowerMaxBytes));
      expect(() => MeteorShowerTable.parse(padded), _rejected('larger than'));
    });

    test('more than the bounded number of showers is rejected', () {
      final String many = _edited((Map<String, dynamic> r) {
        final Map<String, dynamic> first = _shower(r, 0);
        r['showers'] = <Map<String, dynamic>>[
          for (int i = 0; i <= kMeteorShowerMaxCount; i++) <String, dynamic>{...first, 'code': 'S$i'},
        ];
      });
      expect(utf8.encode(many).length, lessThan(kMeteorShowerMaxBytes), reason: 'only the count is over the bound');
      expect(() => MeteorShowerTable.parse(many), _rejected('more than'));
    });

    test('a non-finite or non-numeric coordinate is rejected', () {
      // JSON has no NaN or infinity; a Dart encoder writes them as bare words, which are not valid JSON.
      final String text = File(_fixturePath).readAsStringSync().replaceFirst('"radiantRaDegrees": 120.0', '"radiantRaDegrees": NaN');
      expect(() => MeteorShowerTable.parse(text), _rejected('not valid JSON'));
      expect(
          () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => _shower(r, 0)['radiantRaDegrees'] = '120')),
          _rejected('finite number'));
      // A number too large for a double reads as infinity, which is not finite.
      final String huge = File(_fixturePath).readAsStringSync().replaceFirst('"peakSolarLongitudeDegrees": 100.0', '"peakSolarLongitudeDegrees": 1e999');
      expect(() => MeteorShowerTable.parse(huge), _rejected('finite number'));
    });

    test('a coordinate out of range is rejected', () {
      for (final (String key, Object value) in <(String, Object)>[
        ('peakSolarLongitudeDegrees', 360),
        ('peakSolarLongitudeDegrees', -0.5),
        ('radiantRaDegrees', 360),
        ('radiantRaDegrees', -1),
        ('radiantDecDegrees', 90.5),
        ('radiantDecDegrees', -91),
        ('zenithalHourlyRate', -1),
        ('populationIndex', 11),
      ]) {
        expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => _shower(r, 0)[key] = value)), _rejected('out of range'),
            reason: '$key = $value');
      }
    });

    test('the edges of the ranges are accepted', () {
      final MeteorShowerTable table = MeteorShowerTable.parse(_edited((Map<String, dynamic> r) {
        _shower(r, 0)['peakSolarLongitudeDegrees'] = 0;
        _shower(r, 0)['radiantRaDegrees'] = 0;
        _shower(r, 0)['radiantDecDegrees'] = -90;
        _shower(r, 1)['radiantDecDegrees'] = 90;
        _shower(r, 1)['peakSolarLongitudeDegrees'] = 359.999;
      }));
      expect(table.showers[0].radiantDecDegrees, -90);
      expect(table.showers[1].radiantDecDegrees, 90);
    });

    test('a duplicate code is rejected', () {
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => _shower(r, 1)['code'] = 'XTA')), _rejected('more than once'));
    });

    test('an invalid activity date is rejected, and 29 February is a valid day', () {
      for (final (int month, int day) in <(int, int)>[(13, 1), (0, 5), (4, 31), (2, 30), (6, 0)]) {
        expect(
            () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) =>
                _shower(r, 0)['activityStart'] = <String, int>{'month': month, 'day': day})),
            _rejected('invalid'),
            reason: '$month-$day');
      }
      final MeteorShowerTable leap = MeteorShowerTable.parse(_edited((Map<String, dynamic> r) =>
          _shower(r, 0)['activityStart'] = <String, int>{'month': 2, 'day': 29}));
      expect(leap.showers.first.activityStart, const MeteorMonthDay(2, 29));
    });

    test('an activity window of no length is rejected, and one that wraps the new year is not', () {
      expect(
          () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) {
                _shower(r, 0)['activityStart'] = <String, int>{'month': 6, 'day': 1};
                _shower(r, 0)['activityEnd'] = <String, int>{'month': 6, 'day': 1};
              })),
          _rejected('no length'));
      // Shower B in the fixture runs 28 December to 12 January and is accepted above.
    });

    test('a missing or empty provenance field is rejected', () {
      for (final String field in <String>['source', 'url', 'terms', 'retrievedOn', 'sha256', 'equinoxConvention']) {
        expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => (r['provenance'] as Map<String, dynamic>).remove(field))),
            _rejected(field),
            reason: 'missing $field');
        expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => (r['provenance'] as Map<String, dynamic>)[field] = '  ')),
            _rejected(field),
            reason: 'blank $field');
      }
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r.remove('provenance'))), _rejected('provenance'));
    });

    test('a malformed hash or retrieval date is rejected', () {
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => (r['provenance'] as Map<String, dynamic>)['sha256'] = 'abc')),
          _rejected('sha256'));
      expect(
          () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => (r['provenance'] as Map<String, dynamic>)['retrievedOn'] = '2026-13-45')),
          _rejected('retrievedOn'));
    });

    test('an equinox convention the finder does not convert is rejected', () {
      expect(
          () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => (r['provenance'] as Map<String, dynamic>)['equinoxConvention'] = 'J2000')),
          _rejected('equinoxConvention'));
    });

    test('the schema version, an unknown field and a wrong shape are rejected', () {
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r['schemaVersion'] = 2)), _rejected('schemaVersion'));
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r['script'] = 'x')), _rejected('unknown field'));
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => _shower(r, 0)['extra'] = 1)), _rejected('unknown field'));
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r['showers'] = 'none')), _rejected('showers list'));
      expect(() => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => r['showers'] = <Object>[3])), _rejected('must be an object'));
      expect(() => MeteorShowerTable.parse('[]'), _rejected('must be an object'));
      expect(() => MeteorShowerTable.parse('not json'), _rejected('not valid JSON'));
    });

    test('one bad shower rejects the whole table, so no shower is offered', () {
      expect(
          () => MeteorShowerTable.parse(_edited((Map<String, dynamic> r) => _shower(r, 2)['radiantDecDegrees'] = 200)),
          throwsFormatException);
    });
  });

  group('MeteorShowerTable.load and shared', () {
    final String text = File(_fixturePath).readAsStringSync();

    test('load reads and validates a file from the bundle', () async {
      final _MemoryBundle bundle = _MemoryBundle(<String, Uint8List>{MeteorShowerTable.asset: Uint8List.fromList(utf8.encode(text))});
      final MeteorShowerTable table = await MeteorShowerTable.load(bundle);
      expect(table.showers, hasLength(3));
    });

    test('an oversized file is rejected from its length, before it is decoded', () async {
      final _MemoryBundle bundle =
          _MemoryBundle(<String, Uint8List>{MeteorShowerTable.asset: Uint8List(kMeteorShowerMaxBytes + 1)});
      await expectLater(MeteorShowerTable.load(bundle), throwsA(isA<FormatException>()));
    });

    test('a missing asset throws, and the shared future is not cached after a failure', () async {
      MeteorShowerTable.resetShared();
      // The test bundle has no meteor_showers.json, so a shared load fails; a second call tries again.
      await expectLater(MeteorShowerTable.shared(), throwsA(anything));
      await expectLater(MeteorShowerTable.shared(), throwsA(anything));
      MeteorShowerTable.resetShared();
    });
  });

  group('the shipped flag and the asset', () {
    final bool assetExists = File(MeteorShowerTable.asset).existsSync();

    test('kMeteorShowersShipped equals whether the asset exists', () {
      expect(kMeteorShowersShipped, assetExists);
    });

    test('NOTICE and the declared coverage agree with the flag', () {
      final String notice = File('NOTICE').readAsStringSync().toLowerCase();
      final String coverage = File('docs/celestial-events.md').readAsStringSync();
      if (!kMeteorShowersShipped) {
        // No cleared source: nothing in NOTICE credits shower data and the document says plainly that none ships.
        expect(notice, isNot(contains('meteor')));
        expect(coverage, contains('Meteor showers are not supported by the app'));
        return;
      }
      final MeteorShowerTable table = MeteorShowerTable.parse(File(MeteorShowerTable.asset).readAsStringSync());
      expect(notice, contains(table.provenance.source.toLowerCase()));
    });

    test('the synthetic fixture is never bundled', () {
      final String pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, isNot(contains('meteor_showers_test_table')));
      expect(pubspec, isNot(contains('test/fixtures')));
    });

    test('when the asset ships it is listed in pubspec.yaml, parses and is not synthetic', () {
      final String pubspec = File('pubspec.yaml').readAsStringSync();
      if (!kMeteorShowersShipped) {
        expect(pubspec, isNot(contains(MeteorShowerTable.asset)));
        return;
      }
      expect(pubspec, contains(MeteorShowerTable.asset));
      final MeteorShowerTable table = MeteorShowerTable.parse(File(MeteorShowerTable.asset).readAsStringSync());
      expect(table.provenance.synthetic, isFalse);
    });
  });
}
