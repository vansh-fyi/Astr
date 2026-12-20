// The observing-family example (Phase 16, CAT-07). Each case in
// docs/data/observing-family-vectors.json is computed again here by the app's
// own typed operations and shown by the Flutter example; the web port is held
// to the same file by website/scripts/check-observing-families.mjs.
//
// Inputs are public fixtures or made up: no provider payload, no network.
// After a deliberate change to a case, rewrite the file with
//   WRITE_OBSERVING_VECTORS=1 flutter test <this file>
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/earth_orientation.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/fixed_sky_astrometry.dart';
import 'package:astr/core/engine/ephemeris/geodetic_site.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../../../website/content/flutter/astr_list.dart';
import '../../../../website/content/flutter/astr_widgets.dart';
import '../../../../website/content/flutter/observing_family_example.dart';

const String _vectorsPath = 'docs/data/observing-family-vectors.json';
final bool _write = Platform.environment.containsKey('WRITE_OBSERVING_VECTORS');

const String _sofa = 'test/fixtures/ephemeris/fixed_sky_sofa_reference.json';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

double _double(Object? value) => (value! as num).toDouble();

Map<String, Object?> _fixture(String id, String path, String rights) => <String, Object?>{
      'id': id,
      'path': path,
      'sha256': sha256.convert(File(path).readAsBytesSync()).toString(),
      'rights': rights,
    };

typedef _Place = ({String name, AstronomyObserverSite site});

/// A reference site of the SOFA fixture.
_Place _place(String id) {
  final Map<String, dynamic> m = (_json(_sofa)['sites'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['id'] == id);
  return (
    name: '${id[0].toUpperCase()}${id.substring(1)}',
    site: AstronomyObserverSite(
      latitudeDegrees: _double(m['latitude']),
      longitudeDegrees: _double(m['longitude']),
      timeZoneId: m['timeZone'] as String,
      verifiedHeight: VerifiedEllipsoidalHeight(metres: _double(m['heightMetres']), source: 'reference site'),
    ),
  );
}

Map<String, Object?> _siteJson(_Place place) => <String, Object?>{
      'name': place.name,
      'latitudeDegrees': place.site.latitudeDegrees,
      'longitudeDegrees': place.site.longitudeDegrees,
      'heightMetres': place.site.verifiedHeight!.metres,
    };

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _when(DateTime utc) => '${utc.day} ${_months[utc.month - 1]} ${utc.year} '
    '${'${utc.hour}'.padLeft(2, '0')}:${'${utc.minute}'.padLeft(2, '0')} UTC';

/// The inputs the web port takes from the app instead of computing them: the
/// Earth rotation matrix and the observer's and the Sun's states at [utc].
Map<String, Object?> _chain(SpkType2 kernel, AstronomyObserverSite site, DateTime utc) {
  final UtcTaiOffset offset = LeapSeconds.at(utc).offset;
  final double tdb = EphemerisTime.utcToTdbSeconds(utc, offset);
  final double seconds = utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6;
  final Matrix3 c = celestialToTerrestrial(
      2451545, seconds / 86400, 2451545, (seconds + offset.seconds + 32.184) / 86400);
  final List<double> body = geodeticToBodyFixed(
    latitudeDegrees: site.latitudeDegrees,
    longitudeDegrees: site.longitudeDegrees,
    ellipsoidHeightMetres: site.verifiedHeight!.metres,
    equatorialRadiusKm: 6378.137,
    flattening: 1 / 298.257223563,
  );
  const double rate = 2 * math.pi * 1.00273781191135448 / 86400;
  List<double> celestial(List<double> v) =>
      <double>[for (int i = 0; i < 3; i++) c[0][i] * v[0] + c[1][i] * v[1] + c[2][i] * v[2]];
  final List<double> at = celestial(body);
  final List<double> moving = celestial(<double>[-rate * body[1], rate * body[0], 0]);
  final List<double> earth = kernel.state(399, 0, tdb);
  final List<double> sun = kernel.state(10, 0, tdb);
  return <String, Object?>{
    'tdbSeconds': tdb,
    'celestialToTerrestrial': c,
    'observerKm': <double>[for (int i = 0; i < 3; i++) earth[i] + at[i]],
    'observerVelocityKmPerSecond': <double>[for (int i = 0; i < 3; i++) earth[i + 3] + moving[i]],
    'sunKm': sun.sublist(0, 3),
    'sunVelocityKmPerSecond': sun.sublist(3, 6),
  };
}

Map<String, Object?> _readingJson(ObservingReading reading) => <String, Object?>{
      'values': <Object?>[
        for (final ObservingValue cell in reading.values) <String, Object?>{'label': cell.label, 'value': cell.value},
      ],
      'note': reading.note,
    };

/// One case: what the page shows and what both ports read.
typedef _Case = ({Map<String, Object?> json, ObservingReading reading});

_Case _case({
  required String key,
  required String group,
  required String label,
  required String name,
  required String identifier,
  required String inputs,
  required String operation,
  required ObservingReading reading,
  Map<String, Object?> extra = const <String, Object?>{},
}) =>
    (
      json: <String, Object?>{
        'key': key,
        'group': group,
        'label': label,
        'name': name,
        'identifier': identifier,
        'inputs': inputs,
        'operation': operation,
        ...extra,
        'reading': _readingJson(reading),
      },
      reading: reading,
    );

/// A catalogue record of the SOFA fixture, computed by the app at [utc] and
/// compared with SOFA's answer where the fixture holds one.
Future<_Case> _fixedSky(
  JplObservingEphemeris sut,
  SpkType2 kernel, {
  required String key,
  required String label,
  required String name,
  required String star,
  required String placeId,
  required DateTime utc,
}) async {
  final Map<String, dynamic> record = (_json(_sofa)['stars'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['id'] == star);
  final bool moves = record['pmRaCosDecMasPerYear'] != null;
  final FixedSkyInput input = moves
      ? FixedSkyInput(
          sourceId: 'HIP ${record['hip']}',
          source: 'Hipparcos (CDS I/239); Credit: ESA',
          raDegrees: _double(record['raDegrees']),
          decDegrees: _double(record['decDegrees']),
          epochJulianYear: _double(record['epochJulianYear']),
          properMotion: ProperMotion(
            raCosDecMasPerYear: _double(record['pmRaCosDecMasPerYear']),
            decMasPerYear: _double(record['pmDecMasPerYear']),
          ),
        )
      : FixedSkyInput.stationary(
          raDegrees: _double(record['raDegrees']), decDegrees: _double(record['decDegrees']));
  final _Place place = _place(placeId);
  final AstronomyOutcome<AstronomySkyPosition> outcome =
      await sut.fixedSkyPosition(input: input, instant: utc, site: place.site);
  final Map<String, dynamic>? sofa = (_json(_sofa)['positions'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> p) =>
          p['star'] == star && p['site'] == placeId && DateTime.parse(p['utc'] as String) == utc)
      .firstOrNull;
  final bool computed = outcome is AstronomyComputed<AstronomySkyPosition>;
  final String identifier = moves ? input.sourceId : 'Stored J2000 centre';
  final String frame = moves ? 'ICRS · epoch J1991.25' : 'J2000 · no motion';
  return _case(
    key: key,
    group: 'fixed',
    label: label,
    name: name,
    identifier: identifier,
    inputs: '$frame · ${_when(utc)} · ${place.name}',
    operation: 'fixedSky',
    reading: readFixedSky(outcome),
    extra: <String, Object?>{
      'fixture': 'fixed-sky-sofa',
      'utc': utc.toIso8601String(),
      'site': _siteJson(place),
      'record': <String, Object?>{
        'raDegrees': input.raDegrees,
        'decDegrees': input.decDegrees,
        'epochJulianYear': input.epochJulianYear,
        'pmRaCosDecMasPerYear': input.properMotion?.raCosDecMasPerYear,
        'pmDecMasPerYear': input.properMotion?.decMasPerYear,
      },
      'chain': computed ? _chain(kernel, place.site, utc) : null,
      'computed': computed
          ? <String, Object?>{
              'altitudeDegrees': outcome.value.altitudeDegrees,
              'azimuthDegrees': outcome.value.azimuthDegrees,
            }
          : null,
      'reference': sofa == null
          ? null
          : <String, Object?>{
              'source': 'IAU SOFA 2023-10-11',
              'agreement': 'model',
              'altitudeDegrees': sofa['altitudeDegrees'],
              'azimuthDegrees': sofa['azimuthDegrees'],
              'limitArcseconds': 0.1,
            },
    },
  );
}

/// Great-circle separation of two horizontal directions, arcseconds.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  const double d = math.pi / 180;
  final double h = math.pow(math.sin((altitude2 - altitude1) * d / 2), 2) +
      math.cos(altitude1 * d) * math.cos(altitude2 * d) * math.pow(math.sin((azimuth2 - azimuth1) * d / 2), 2);
  return 2 * math.asin(math.sqrt(h.clamp(0.0, 1.0))) / d * 3600;
}

/// Equal in shape and text; numbers to a part in 10^9.
void _expectSame(Object? actual, Object? expected, String where) {
  if (expected is Map) {
    expect(actual, isA<Map<dynamic, dynamic>>(), reason: where);
    final Map<dynamic, dynamic> map = actual! as Map<dynamic, dynamic>;
    expect(map.keys.toSet(), expected.keys.toSet(), reason: where);
    for (final Object? key in expected.keys) {
      _expectSame(map[key], expected[key], '$where.$key');
    }
  } else if (expected is List) {
    expect(actual, hasLength(expected.length), reason: where);
    for (int i = 0; i < expected.length; i++) {
      _expectSame((actual! as List<dynamic>)[i], expected[i], '$where[$i]');
    }
  } else if (expected is num) {
    expect(actual, isA<num>(), reason: where);
    expect((actual! as num).toDouble(),
        closeTo(expected.toDouble(), 1e-9 * math.max(1, expected.abs().toDouble())), reason: where);
  } else {
    expect(actual, expected, reason: where);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  final Map<String, _Case> cases = <String, _Case>{};
  late Map<String, Object?> vectors;

  setUpAll(() async {
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    final JplObservingEphemeris sut = JplObservingEphemeris(loadKernel: () async => kernel);
    final List<_Case> built = <_Case>[
      await _fixedSky(sut, kernel,
          key: 'star',
          label: 'Star',
          name: 'Arcturus',
          star: 'arcturus',
          placeId: 'sydney',
          utc: DateTime.utc(2026, 12, 19, 22)),
      await _fixedSky(sut, kernel,
          key: 'date-limit',
          label: 'Unsupported date',
          name: 'Arcturus',
          star: 'arcturus',
          placeId: 'sydney',
          utc: DateTime.utc(2027, 3, 1, 22)),
    ];
    for (final _Case built_ in built) {
      cases[built_.json['key']! as String] = built_;
    }
    vectors = <String, Object?>{
      'schema': 1,
      'scope': 'Public and made-up inputs only. Agreement with a reference is agreement between models, '
          'not accuracy on the sky. Written by test/features/catalog/presentation/observing_family_example_test.dart.',
      'fixtures': <Object?>[
        _fixture('fixed-sky-sofa', _sofa,
            'Hipparcos (CDS I/239), Credit: ESA, CC BY-NC 3.0 IGO; IAU SOFA reference values'),
      ],
      'cases': <Object?>[for (final _Case built_ in built) built_.json],
    };
    if (_write) {
      File(_vectorsPath).writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(vectors)}\n');
    }
  });

  test('the committed vectors are what the app computes today', () {
    _expectSame(jsonDecode(jsonEncode(vectors)), _json(_vectorsPath), 'vectors');
  });

  test('every computed value agrees with its independent reference', () {
    int compared = 0;
    for (final _Case built in cases.values) {
      final Object? reference = built.json['reference'];
      if (reference == null) continue;
      final Map<String, Object?> expected = reference as Map<String, Object?>;
      final Map<String, Object?> actual = built.json['computed']! as Map<String, Object?>;
      expect(
          _separation(_double(actual['altitudeDegrees']), _double(actual['azimuthDegrees']),
              _double(expected['altitudeDegrees']), _double(expected['azimuthDegrees'])),
          lessThanOrEqualTo(_double(expected['limitArcseconds'])),
          reason: built.json['key']! as String);
      compared++;
    }
    expect(compared, greaterThanOrEqualTo(1));
  });

  /// Pumps one case as the page draws it.
  Future<void> show(WidgetTester tester, String key, {double width = 610, double textScale = 1}) async {
    final _Case built = cases[key]!;
    tester.view.physicalSize = Size(width, 987);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 987), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: ObservingFamilyExample(
              name: built.json['name']! as String,
              identifier: built.json['identifier']! as String,
              inputs: built.json['inputs']! as String,
              reading: built.reading,
            ),
          ),
        ),
      ),
    ));
  }

  /// The card holds the name, the identifier, every cell and at most one pill.
  void expectCard(WidgetTester tester, String key) {
    final _Case built = cases[key]!;
    expect(find.text(built.json['name']! as String), findsOneWidget);
    expect(find.text(built.json['identifier']! as String), findsOneWidget);
    expect(find.byType(AstrReadout), findsNWidgets(built.reading.values.length));
    final int missing = built.reading.values.where((ObservingValue v) => v.value == null).length;
    expect(find.text(observingPlaceholder), findsNWidgets(missing));
    for (final ObservingValue cell in built.reading.values) {
      if (cell.value != null) expect(find.text(cell.value!), findsOneWidget);
    }
    final String? note = built.reading.note;
    expect(find.byType(AstrPill), note == null ? findsNothing : findsOneWidget);
    if (note != null) expect(find.text(note), findsOneWidget);
    if (missing > 0) expect(note, isNotNull, reason: '$key: an unavailable value needs its reason');
  }

  testWidgets('a computed case shows the corrected direction and no pill', (WidgetTester tester) async {
    await show(tester, 'star');
    expectCard(tester, 'star');
    expect(cases['star']!.reading.values.every((ObservingValue v) => v.value != null), isTrue);
  });

  testWidgets('an unavailable case keeps its identity and says why once', (WidgetTester tester) async {
    await show(tester, 'date-limit');
    expectCard(tester, 'date-limit');
    expect(cases['date-limit']!.reading.note, 'Date not supported');
  });

  testWidgets('every case fits a narrow screen at double text size', (WidgetTester tester) async {
    for (final String key in cases.keys) {
      await show(tester, key, width: 320, textScale: 2);
      expect(tester.takeException(), isNull, reason: key);
    }
  });
}
