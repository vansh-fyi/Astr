// Artificial satellite observing (Phase 16, D-06, D-07, D-08, D-10).
// Thresholds were predeclared in docs/satellite-qualification.md before any
// comparison.
//
// Public evidence: the published Vallado SGP4 verification cases, and a
// separate CSPICE and ERFA chain for states, directions and passes (committed
// fixtures). Real CelesTrak elements are compared from a local, git-ignored
// dataset; that group is skipped where
// scripts/ephemeris/generate_satellite_reference.py has not built it.
//
// No class element-age limit is measured, so every computed case here runs
// inside a test-only age window, except the group that checks the one
// provisional station limit (the owner's decision of 2026-12-25).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/sgp4_propagator.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter_test/flutter_test.dart';

const String _referencePath = 'test/fixtures/ephemeris/satellite_pass_reference.json';
const String _localPath = 'data/reference-cache/celestrak-gp/pass-dataset.json';
const String _elementPath = 'test/fixtures/ephemeris/sgp4/SGP4-VER.TLE';
const String _outputPath = 'test/fixtures/ephemeris/sgp4/tforverf.out';

// Predeclared thresholds.
const double _publishedPositionKm = 1e-4;
const double _publishedVelocity = 1e-7;
const double _referencePositionKm = 0.01;
const double _referenceVelocity = 1e-5;
const double _directionDegrees = 0.01;
const double _rangeKm = 0.1;
const Duration _passTime = Duration(seconds: 1);
const double _peakAltitudeDegrees = 0.01;
const double _peakDirectionDegrees = 0.05;
const double _azimuthDegrees = 0.1;

const Map<SatelliteOrbitClass, Duration> _testAge = <SatelliteOrbitClass, Duration>{
  SatelliteOrbitClass.nearEarth: Duration(days: 30),
  SatelliteOrbitClass.deepSpace: Duration(days: 30),
  SatelliteOrbitClass.synchronousResonance: Duration(days: 30),
  SatelliteOrbitClass.halfDayResonance: Duration(days: 30),
};

final ObjectId _id = ObjectId.parse('1FXT000000001');
const Provenance _identity = Provenance(provider: 'fixture', schemaVersion: 1);

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

SatelliteOrbitInput _orbit(
  Map<String, dynamic> el, {
  String source = 'celestrak-gp',
  int schemaVersion = 1,
  double? eccentricity,
  ObjectId? objectId,
  String solutionId = 'case',
}) =>
    SatelliteOrbitInput(
      objectId: objectId ?? _id,
      source: source,
      solutionId: solutionId,
      schemaVersion: schemaVersion,
      epoch: DateTime.parse(el['epochUtc'] as String),
      fetchedAt: DateTime.utc(2026, 12, 19),
      elements: SatelliteMeanElements(
        meanMotionRevolutionsPerDay: (el['meanMotion'] as num).toDouble(),
        eccentricity: eccentricity ?? (el['eccentricity'] as num).toDouble(),
        inclinationDegrees: (el['inclination'] as num).toDouble(),
        ascendingNodeDegrees: (el['ascendingNode'] as num).toDouble(),
        argumentOfPericenterDegrees: (el['argumentOfPericenter'] as num).toDouble(),
        meanAnomalyDegrees: (el['meanAnomaly'] as num).toDouble(),
        bstar: (el['bstar'] as num).toDouble(),
      ),
    );

Sgp4Propagator _propagator(SatelliteOrbitInput orbit) => Sgp4Propagator(
      epochUtc: orbit.epoch,
      meanMotionRevolutionsPerDay: orbit.elements.meanMotionRevolutionsPerDay,
      eccentricity: orbit.elements.eccentricity,
      inclinationDegrees: orbit.elements.inclinationDegrees,
      ascendingNodeDegrees: orbit.elements.ascendingNodeDegrees,
      argumentOfPericenterDegrees: orbit.elements.argumentOfPericenterDegrees,
      meanAnomalyDegrees: orbit.elements.meanAnomalyDegrees,
      bstar: orbit.elements.bstar,
    );

AstronomyObserverSite _site(Map<String, dynamic> m, {String zone = 'UTC'}) => AstronomyObserverSite(
      latitudeDegrees: (m['latitude'] as num).toDouble(),
      longitudeDegrees: (m['longitude'] as num).toDouble(),
      timeZoneId: zone,
      verifiedHeight:
          VerifiedEllipsoidalHeight(metres: (m['heightMetres'] as num).toDouble(), source: 'reference site'),
    );

CatalogueObservationRequest _request(
  AstronomyObserverSite site,
  DateTime instant, {
  DateTime? until,
  SatelliteOrbitInput? orbit,
}) =>
    CatalogueObservationRequest(objectId: _id, site: site, instant: instant, until: until, orbit: orbit);

/// Angle between two horizontal directions, degrees.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  List<double> unit(double altitude, double azimuth) {
    final double a = altitude * math.pi / 180;
    final double z = azimuth * math.pi / 180;
    return <double>[math.cos(a) * math.cos(z), math.cos(a) * math.sin(z), math.sin(a)];
  }

  final List<double> u = unit(altitude1, azimuth1);
  final List<double> v = unit(altitude2, azimuth2);
  final List<double> cross = <double>[
    u[1] * v[2] - u[2] * v[1],
    u[2] * v[0] - u[0] * v[2],
    u[0] * v[1] - u[1] * v[0],
  ];
  final double dot = u[0] * v[0] + u[1] * v[1] + u[2] * v[2];
  return math.atan2(math.sqrt(cross.fold<double>(0, (double s, double c) => s + c * c)), dot) * 180 / math.pi;
}

double _azimuthGap(double a, double b) => ((a - b + 540) % 360 - 180).abs();

double _distance(List<double> a, List<dynamic> b) => math.sqrt(<int>[0, 1, 2]
    .fold<double>(0, (double s, int i) => s + math.pow(a[i] - (b[i] as num).toDouble(), 2)));

/// The largest differences seen, printed for the qualification record.
final Map<String, double> _measured = <String, double>{};

void _within(String key, double value, double limit, String where) {
  _measured[key] = math.max(_measured[key] ?? 0, value);
  expect(value, lessThanOrEqualTo(limit), reason: '$key at $where');
}

Future<void> _compare(Map<String, dynamic> reference, String group) async {
  final String name = '$group ${reference['name']}';
  final SatelliteObserving sut = SatelliteObserving.withElementAge(_testAge);
  final SatelliteOrbitInput orbit = _orbit(reference['elements'] as Map<String, dynamic>);
  final AstronomyObserverSite site = _site(reference['site'] as Map<String, dynamic>);
  final Sgp4Propagator propagator = _propagator(orbit);

  for (final Map<String, dynamic> sample in (reference['samples'] as List<dynamic>).cast<Map<String, dynamic>>()) {
    final DateTime at = DateTime.parse(sample['utc'] as String);
    final Sgp4State state =
        propagator.propagate(at.difference(orbit.epoch).inMicroseconds / Duration.microsecondsPerMinute);
    _within('$group state km', _distance(state.positionKm, sample['position'] as List<dynamic>),
        _referencePositionKm, '$name $at');
    _within('$group velocity km/s', _distance(state.velocityKmPerSecond, sample['velocity'] as List<dynamic>),
        _referenceVelocity, '$name $at');
    final CatalogueObservation<CelestialPosition> answer =
        await sut.position(_request(site, at), orbit, name: 'x', identity: _identity);
    final CelestialPosition seen = answer.computation!;
    _within(
        '$group direction degrees',
        _separation(seen.altitude, seen.azimuth, (sample['altitude'] as num).toDouble(),
            (sample['azimuth'] as num).toDouble()),
        _directionDegrees,
        '$name $at');
    _within('$group range km', (seen.distance * 149597870.7 - (sample['rangeKm'] as num).toDouble()).abs(),
        _rangeKm, '$name $at');
    expect(seen.magnitude.isNaN, isTrue);
  }

  final CatalogueObservation<List<GeometricPass>> answer = await sut.geometricPasses(
      _request(site, DateTime.parse(reference['start'] as String),
          until: DateTime.parse(reference['end'] as String)),
      orbit,
      identity: _identity);
  final List<GeometricPass> passes = answer.computation!;
  final List<Map<String, dynamic>> expected = (reference['passes'] as List<dynamic>).cast<Map<String, dynamic>>();
  expect(passes, hasLength(expected.length), reason: name);
  for (int i = 0; i < passes.length; i++) {
    final GeometricPass pass = passes[i];
    final Map<String, dynamic> want = expected[i];
    final String where = '$name pass $i';
    void time(DateTime? got, String key) {
      if (want[key] == null) {
        expect(got, isNull, reason: '$key $where');
        return;
      }
      _within('$group $key seconds', got!.difference(DateTime.parse(want[key] as String)).inMicroseconds.abs() / 1e6,
          _passTime.inMicroseconds / 1e6, where);
    }

    time(pass.riseUtc, 'rise');
    time(pass.peakUtc, 'peak');
    time(pass.setUtc, 'set');
    _within('$group peak altitude degrees', (pass.peakAltitudeDegrees - (want['peakAltitude'] as num)).abs(),
        _peakAltitudeDegrees, where);
    _within(
        '$group peak direction degrees',
        _separation(pass.peakAltitudeDegrees, pass.peakAzimuthDegrees, (want['peakAltitude'] as num).toDouble(),
            (want['peakAzimuth'] as num).toDouble()),
        _peakDirectionDegrees,
        where);
    if (want['rise'] != null) {
      _within('$group rise azimuth degrees',
          _azimuthGap(pass.riseAzimuthDegrees!, (want['riseAzimuth'] as num).toDouble()), _azimuthDegrees, where);
    } else {
      expect(pass.riseAzimuthDegrees, isNull);
    }
    if (want['set'] != null) {
      _within('$group set azimuth degrees',
          _azimuthGap(pass.setAzimuthDegrees!, (want['setAzimuth'] as num).toDouble()), _azimuthDegrees, where);
    } else {
      expect(pass.setAzimuthDegrees, isNull);
    }
  }
}

/// One published element set: its two lines and the verification run times.
typedef _Published = ({String number, SatelliteOrbitInput orbit, double start, double stop, double step});

List<_Published> _publishedElements() {
  final List<String> lines = File(_elementPath).readAsLinesSync();
  return <_Published>[
    for (int i = 0; i + 1 < lines.length; i++)
      if (lines[i].startsWith('1 ') && lines[i + 1].startsWith('2 ')) _parse(lines[i], lines[i + 1]),
  ];
}

_Published _parse(String first, String second) {
  double field(String line, int from, int to) => double.parse(line.substring(from, to).trim());
  final int twoDigit = int.parse(first.substring(18, 20));
  final DateTime epoch = DateTime.utc(twoDigit < 57 ? 2000 + twoDigit : 1900 + twoDigit)
      .add(Duration(microseconds: ((field(first, 20, 32) - 1) * Duration.microsecondsPerDay).round()));
  final String drag = first.substring(53, 61);
  final List<String> run = second.substring(69).trim().split(RegExp(r'\s+'));
  return (
    number: int.parse(first.substring(2, 7)).toString(),
    orbit: _orbit(<String, dynamic>{
      'epochUtc': epoch.toIso8601String(),
      'meanMotion': field(second, 52, 63),
      'eccentricity': double.parse('0.${second.substring(26, 33).trim()}'),
      'inclination': field(second, 8, 16),
      'ascendingNode': field(second, 17, 25),
      'argumentOfPericenter': field(second, 34, 42),
      'meanAnomaly': field(second, 43, 51),
      'bstar': double.parse('${drag[0].trim()}0.${drag.substring(1, 6).trim()}') *
          math.pow(10, int.parse(drag.substring(6, 8))),
    }),
    start: double.parse(run[0]),
    stop: double.parse(run[1]),
    step: double.parse(run[2]),
  );
}

/// The published output, one block of `[minutes, x, y, z, vx, vy, vz]` rows
/// for each element set, in file order.
List<(String, List<List<double>>)> _publishedOutput() {
  final List<(String, List<List<double>>)> blocks = <(String, List<List<double>>)>[];
  for (final String line in File(_outputPath).readAsLinesSync()) {
    final List<String> parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length == 2 && parts[1] == 'xx') {
      blocks.add((parts[0], <List<double>>[]));
    } else if (parts.length >= 7) {
      blocks.last.$2.add(<double>[for (int i = 0; i < 7; i++) double.parse(parts[i])]);
    }
  }
  return blocks;
}

/// Every published line of one case, and a refusal where the run stopped.
void _verifyPublished(_Published published, List<List<double>> rows) {
  final Sgp4Propagator propagator = _propagator(published.orbit);
  for (final List<double> row in rows) {
    final Sgp4State state = propagator.propagate(row[0]);
    final String where = '${published.number} at ${row[0]}';
    _within('published position km', _distance(state.positionKm, row.sublist(1, 4)), _publishedPositionKm, where);
    _within('published velocity km/s', _distance(state.velocityKmPerSecond, row.sublist(4)), _publishedVelocity,
        where);
  }
  final double last = rows.last[0];
  if (rows.length > 1 && last >= published.stop - 1e-6) return;
  final double next =
      last == 0 && published.start != 0 ? published.start : math.min(last + published.step, published.stop);
  expect(() => propagator.propagate(next), throwsA(isA<Sgp4Exception>()),
      reason: '${published.number} should stop at $next');
}

void main() {
  final Map<String, dynamic> reference = _json(_referencePath);
  final List<Map<String, dynamic>> cases = (reference['cases'] as List<dynamic>).cast<Map<String, dynamic>>();
  Map<String, dynamic> named(String name) => cases.firstWhere((Map<String, dynamic> c) => c['name'] == name);

  tearDownAll(() {
    // ignore: avoid_print
    print(const JsonEncoder.withIndent('  ').convert(_measured));
  });

  group('published Vallado cases', () {
    final List<_Published> elements = _publishedElements();
    final List<(String, List<List<double>>)> output = _publishedOutput();

    test('the two published files pair up', () {
      expect(elements, hasLength(output.length));
      for (int i = 0; i < elements.length; i++) {
        expect(output[i].$1, elements[i].number);
      }
    });

    test('every case matches every published line, and stops where it stops', () {
      final Map<String, int> branches = <String, int>{};
      for (int i = 0; i < elements.length; i++) {
        final _Published published = elements[i];
        if (published.number == '33334') {
          // The model cannot start this case. The published driver still
          // writes its arrays, so the one line repeats the case before.
          expect(output[i].$2.single.sublist(1), output[i - 1].$2.last.sublist(1));
          expect(() => _propagator(published.orbit), throwsA(isA<Sgp4Exception>()));
          continue;
        }
        _verifyPublished(published, output[i].$2);
        final String branch = SatelliteObserving.classOf(_propagator(published.orbit)).name;
        branches[branch] = (branches[branch] ?? 0) + 1;
      }
      expect(elements, hasLength(33));
      expect(branches.keys.toSet(), SatelliteOrbitClass.values.map((SatelliteOrbitClass c) => c.name).toSet());
      _measured['published cases $branches'] = 0;
    });

    test('the order of evaluation does not matter', () {
      // Cases 09880 (half-day) and 28626 (synchronous) use the integrator.
      for (final String number in <String>['9880', '28626']) {
        final _Published published = elements.firstWhere((_Published p) => p.number == number);
        final Sgp4Propagator propagator = _propagator(published.orbit);
        const List<double> times = <double>[-2880, -720, -1, 0, 1, 719.5, 720, 4321, 100000];
        final List<List<double>> forward = <List<double>>[
          for (final double t in times) propagator.propagate(t).positionKm,
        ];
        for (final int i in <int>[8, 0, 4, 7, 1, 3, 8, 2, 6, 5]) {
          expect(propagator.propagate(times[i]).positionKm, forward[i], reason: '$number at ${times[i]}');
          expect(_propagator(published.orbit).propagate(times[i]).positionKm, forward[i]);
        }
      }
    });
  });

  group('deep-space passes against the separate chain', () {
    const Map<String, SatelliteOrbitClass> expected = <String, SatelliteOrbitClass>{
      'half-day-08195': SatelliteOrbitClass.halfDayResonance,
      'gps-28129': SatelliteOrbitClass.deepSpace,
      'synchronous-24208-always-above': SatelliteOrbitClass.synchronousResonance,
      'synchronous-28626-never': SatelliteOrbitClass.synchronousResonance,
    };
    for (final MapEntry<String, SatelliteOrbitClass> one in expected.entries) {
      test(one.key, () async {
        expect(SatelliteObserving.classOf(_propagator(_orbit(named(one.key)['elements'] as Map<String, dynamic>))),
            one.value);
        await _compare(named(one.key), 'reference');
      });
    }

    test('one stays above the horizon and one never rises', () {
      final Map<String, dynamic> above =
          (named('synchronous-24208-always-above')['passes'] as List<dynamic>).single as Map<String, dynamic>;
      expect(above['rise'], isNull);
      expect(above['set'], isNull);
      expect(named('synchronous-28626-never')['passes'], isEmpty);
    });
  });

  group('near-Earth passes against the separate chain', () {
    for (final String name in <String>[
      'near-earth-06251',
      'near-earth-06251-clipped',
      'sun-synchronous-28057',
      'zenith',
      'north-wrap',
      'grazing',
      'short',
      'sliver',
      'longitude-east',
      'longitude-west',
    ]) {
      test(name, () => _compare(named(name), 'reference'));
    }

    test('the cases are what their names say', () {
      List<Map<String, dynamic>> passes(String name) =>
          (named(name)['passes'] as List<dynamic>).cast<Map<String, dynamic>>();
      double peak(String name) => (passes(name).single['peakAltitude'] as num).toDouble();
      expect(peak('zenith'), greaterThan(89));
      expect(peak('grazing'), inInclusiveRange(0.001, 0.1));
      expect(peak('short'), inInclusiveRange(0.5, 1.5));
      // Above the horizon for less than the search step, between two samples.
      final Map<String, dynamic> sliver = passes('sliver').single;
      final DateTime start = DateTime.parse(named('sliver')['start'] as String);
      final int rise = DateTime.parse(sliver['rise'] as String).difference(start).inMicroseconds;
      final int set = DateTime.parse(sliver['set'] as String).difference(start).inMicroseconds;
      expect(rise ~/ 30000000, set ~/ 30000000);
      expect(_azimuthGap((passes('north-wrap').single['peakAzimuth'] as num).toDouble(), 0), lessThan(5));
      expect(passes('near-earth-06251-clipped').first['rise'], isNull);
      expect(passes('near-earth-06251-clipped').last['set'], isNull);
    });
  });

  group(
    'real element sets against the separate chain (local only)',
    () {
      late final List<Map<String, dynamic>> real =
          (_json(_localPath)['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

      test('low, medium and geodetic sets', () async {
        expect(real, isNotEmpty);
        for (final Map<String, dynamic> one in real) {
          await _compare(one, 'local');
        }
      });
    },
    skip: File(_localPath).existsSync() ? false : 'The local CelesTrak dataset is not built here.',
  );

  group('the service', () {
    final Map<String, dynamic> near = named('near-earth-06251');
    final AstronomyObserverSite site = _site(near['site'] as Map<String, dynamic>);
    final SatelliteOrbitInput orbit = _orbit(near['elements'] as Map<String, dynamic>);
    final DateTime from = DateTime.parse(near['start'] as String);
    final DateTime to = DateTime.parse(near['end'] as String);

    test('the catalogue contract gives a satellite identity its passes and nothing else', () async {
      final CatalogueObservingImpl sut = _contract(SatelliteObserving.withElementAge(_testAge));
      final CatalogueObservationRequest request = _request(site, from, until: to, orbit: orbit);
      final CatalogueObservation<List<GeometricPass>> passes = await sut.geometricPasses(request);
      expect(passes.computation, hasLength((near['passes'] as List<dynamic>).length));
      expect((await sut.position(request)).computation!.name, 'Synthetic satellite');
      expect(await sut.dailyEvents(request), _refused(CatalogueUnsupportedCause.operationNotOffered));
      expect(await sut.estimatedMagnitude(request), _refused(CatalogueUnsupportedCause.operationNotOffered));
      expect(await sut.geometricPasses(_request(site, from, until: to)),
          _refused(CatalogueUnsupportedCause.orbitSolutionMissing));
    });

    test('the civil time zone does not change the calculation', () async {
      final SatelliteObserving sut = SatelliteObserving.withElementAge(_testAge);
      Future<List<GeometricPass>?> passes(String zone) async => (await sut.geometricPasses(
              _request(_site(near['site'] as Map<String, dynamic>, zone: zone), from, until: to), orbit,
              identity: _identity))
          .computation;
      expect(await passes('Pacific/Kiritimati'), await passes('UTC'));
    });

    Future<CatalogueObservation<List<GeometricPass>>> search(
      SatelliteObserving sut,
      SatelliteOrbitInput input, {
      AstronomyObserverSite? at,
      DateTime? start,
      DateTime? end,
    }) =>
        sut.geometricPasses(_request(at ?? site, start ?? from, until: end ?? to, orbit: input), input,
            identity: _identity);

    Future<CatalogueObservation<CelestialPosition>> look(
      SatelliteObserving sut,
      SatelliteOrbitInput input, {
      AstronomyObserverSite? at,
      DateTime? instant,
    }) =>
        sut.position(_request(at ?? site, instant ?? from, orbit: input), input, name: 'x', identity: _identity);

    test('elements older than the class window are refused, both sides of the epoch', () async {
      final SatelliteObserving sut = SatelliteObserving.withElementAge(
          <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: const Duration(days: 1)});
      const Duration day = Duration(days: 1);
      const Duration tick = Duration(microseconds: 1);
      for (final DateTime edge in <DateTime>[orbit.epoch.add(day), orbit.epoch.subtract(day)]) {
        expect((await look(sut, orbit, instant: edge)).computation, isNotNull);
      }
      expect(await look(sut, orbit, instant: orbit.epoch.add(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(await look(sut, orbit, instant: orbit.epoch.subtract(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      // The interval's end counts as well: no passes, not an empty list.
      expect(await search(sut, orbit, start: orbit.epoch, end: orbit.epoch.add(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
    });

    test('a class without a window is refused while others compute', () async {
      final SatelliteObserving sut = SatelliteObserving.withElementAge(
          <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.deepSpace: const Duration(days: 30)});
      expect(await look(sut, orbit), _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
      final Map<String, dynamic> gps = named('gps-28129');
      expect(
          (await look(sut, _orbit(gps['elements'] as Map<String, dynamic>),
                  at: _site(gps['site'] as Map<String, dynamic>),
                  instant: DateTime.parse(gps['start'] as String)))
              .computation,
          isNotNull);
    });

    test('a decayed satellite has its own reason and no partial passes', () async {
      _Published published(String number) => _publishedElements().firstWhere((_Published p) => p.number == number);
      final SatelliteObserving sut = SatelliteObserving.withElementAge(_testAge);
      // Case 29141 is in its last day: drag takes it down within eight hours.
      final SatelliteOrbitInput decaying = published('29141').orbit;
      final DateTime epoch = decaying.epoch;
      expect((await look(sut, decaying, instant: epoch)).computation, isNotNull);
      // The bare model gives a state again 1376 minutes on, far from perigee.
      expect(_propagator(decaying).propagate(1376).positionKm, hasLength(3));
      for (final Duration later in const <Duration>[Duration(hours: 8), Duration(minutes: 1376)]) {
        expect(await look(sut, decaying, instant: epoch.add(later)), _refused(CatalogueUnsupportedCause.orbitDecayed));
      }
      expect(await search(sut, decaying, start: epoch, end: epoch.add(const Duration(hours: 8))),
          _refused(CatalogueUnsupportedCause.orbitDecayed));
      // Case 28872 already dips below the ground at its epoch.
      final SatelliteOrbitInput lost = published('28872').orbit;
      expect(await look(sut, lost, instant: lost.epoch), _refused(CatalogueUnsupportedCause.orbitDecayed));
    });

    test('a low orbit needs a verified height and a high one does not', () async {
      final SatelliteObserving sut = SatelliteObserving.withElementAge(_testAge);
      AstronomyObserverSite unverified(Map<String, dynamic> m, {bool ground = true}) => AstronomyObserverSite(
            latitudeDegrees: (m['latitude'] as num).toDouble(),
            longitudeDegrees: (m['longitude'] as num).toDouble(),
            timeZoneId: 'UTC',
            isGroundSite: ground,
          );
      final CatalogueObservation<List<GeometricPass>> low =
          await search(sut, orbit, at: unverified(near['site'] as Map<String, dynamic>));
      expect((low as CatalogueObservationNotComputed<List<GeometricPass>>).outcome,
          isA<AstronomyVerifiedHeightRequired<List<GeometricPass>>>());
      expect(low.computation, isNull);

      final Map<String, dynamic> gps = named('gps-28129');
      final SatelliteOrbitInput high = _orbit(gps['elements'] as Map<String, dynamic>);
      final DateTime at = DateTime.parse(gps['start'] as String);
      expect((await look(sut, high, at: unverified(gps['site'] as Map<String, dynamic>), instant: at)).computation,
          isNotNull);
      final CatalogueObservation<CelestialPosition> aloft = await look(sut, high,
          at: unverified(gps['site'] as Map<String, dynamic>, ground: false), instant: at);
      expect((aloft as CatalogueObservationNotComputed<CelestialPosition>).outcome,
          isA<AstronomyVerifiedHeightRequired<CelestialPosition>>());
    });

    test('dates and inputs outside the limits are refused before any pass answer', () async {
      final SatelliteObserving sut = SatelliteObserving.withElementAge(<SatelliteOrbitClass, Duration>{
        for (final SatelliteOrbitClass c in SatelliteOrbitClass.values) c: const Duration(days: 40000),
      });
      // Straddles the end of the verified coverage, read from the constants:
      // JplOperationCoverage.rotationEndUtc, or LeapSeconds.verifiedUntil when
      // that comes first.
      final DateTime coverageEnd = JplOperationCoverage.rotationEndUtc.isBefore(LeapSeconds.verifiedUntil)
          ? JplOperationCoverage.rotationEndUtc
          : LeapSeconds.verifiedUntil;
      final CatalogueObservation<List<GeometricPass>> late_ = await search(sut, orbit,
          start: coverageEnd.subtract(const Duration(hours: 1)), end: coverageEnd.add(const Duration(hours: 1)));
      expect((late_ as CatalogueObservationNotComputed<List<GeometricPass>>).outcome,
          isA<AstronomyDateUnsupported<List<GeometricPass>>>());

      Matcher invalid<T>() => isA<CatalogueObservationNotComputed<T>>().having(
          (CatalogueObservationNotComputed<T> a) => (a.outcome as AstronomyFailure<T>).kind,
          'kind',
          AstronomyFailureKind.invalidInput);
      expect(await search(sut, orbit, end: from.add(const Duration(days: 10, microseconds: 1))),
          invalid<List<GeometricPass>>());
      expect(await sut.geometricPasses(_request(site, from, orbit: orbit), orbit, identity: _identity),
          invalid<List<GeometricPass>>());
      expect(
          await look(sut, orbit,
              at: const AstronomyObserverSite(latitudeDegrees: 91, longitudeDegrees: 0, timeZoneId: 'UTC')),
          invalid<CelestialPosition>());
      expect(
          await look(sut, orbit,
              at: const AstronomyObserverSite(
                  latitudeDegrees: 0,
                  longitudeDegrees: 0,
                  timeZoneId: 'UTC',
                  verifiedHeight: VerifiedEllipsoidalHeight(metres: 20000, source: 'balloon'))),
          invalid<CelestialPosition>());

      final Map<String, dynamic> el = near['elements'] as Map<String, dynamic>;
      for (final SatelliteOrbitInput bad in <SatelliteOrbitInput>[
        _orbit(el, source: 'elsewhere'),
        _orbit(el, schemaVersion: 2),
        _orbit(el, eccentricity: 1),
        _orbit(el, eccentricity: -0.001),
        _orbit(el, eccentricity: double.nan),
        _orbit(<String, dynamic>{...el, 'meanMotion': 0}),
        _orbit(<String, dynamic>{...el, 'inclination': 181}),
        _orbit(<String, dynamic>{...el, 'epochUtc': '1900-01-01T00:00:00Z'}),
      ]) {
        expect(await look(sut, bad), _refused(CatalogueUnsupportedCause.orbitSolutionRejected));
        expect(await search(sut, bad), _refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      }
    });

    test('no class has an element-age limit, so another object computes nothing', () async {
      expect(SatelliteObserving.qualifiedElementAge, isEmpty);
      final CatalogueObservingImpl sut = _contract(SatelliteObserving());
      final CatalogueObservationRequest request = _request(site, from, until: to, orbit: orbit);
      expect(await sut.position(request), _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
      expect(await sut.geometricPasses(request), _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
    });
  });

  group('the provisional station limit (owner waiver, 2026-12-25)', () {
    final Map<String, dynamic> near = named('near-earth-06251');
    final AstronomyObserverSite site = _site(near['site'] as Map<String, dynamic>);
    final Map<String, dynamic> el = near['elements'] as Map<String, dynamic>;
    final ObjectId station = ObjectId.parse(kIssObjectId);
    const Duration day = Duration(days: 1);
    const Duration tick = Duration(microseconds: 1);

    SatelliteOrbitInput issOrbit({
      ObjectId? objectId,
      String? solutionId,
      String source = 'celestrak-gp',
      int schemaVersion = 1,
      Map<String, dynamic>? elements,
    }) {
      final Map<String, dynamic> use = elements ?? el;
      return _orbit(use,
          objectId: objectId ?? station,
          solutionId: solutionId ?? '$kIssNoradNumber@${use['epochUtc']}',
          source: source,
          schemaVersion: schemaVersion);
    }

    final SatelliteOrbitInput orbit = issOrbit();
    final DateTime epoch = orbit.epoch;

    Future<CatalogueObservation<CelestialPosition>> look(SatelliteObserving sut, SatelliteOrbitInput input,
            DateTime instant) =>
        sut.position(
            CatalogueObservationRequest(objectId: input.objectId, site: site, instant: instant, orbit: input), input,
            name: 'x', identity: _identity);

    Future<CatalogueObservation<List<GeometricPass>>> search(
            SatelliteObserving sut, SatelliteOrbitInput input, DateTime start, DateTime end) =>
        sut.geometricPasses(
            CatalogueObservationRequest(
                objectId: input.objectId, site: site, instant: start, until: end, orbit: input),
            input,
            identity: _identity);

    Future<CatalogueObservation<SatelliteTrack>> track(
            SatelliteObserving sut, SatelliteOrbitInput input, DateTime from, {DateTime? until}) =>
        sut.track(
            CatalogueObservationRequest(
                objectId: input.objectId, site: site, instant: from, until: until, orbit: input),
            input,
            identity: _identity);

    test('the station computes at its epoch and at exactly one day either side, inclusive', () async {
      final SatelliteObserving sut = SatelliteObserving();
      for (final DateTime at in <DateTime>[epoch, epoch.add(day), epoch.subtract(day)]) {
        expect((await look(sut, orbit, at)).computation, isNotNull, reason: '$at');
      }
      expect((await search(sut, orbit, epoch, epoch.add(day))).computation, isNotNull);
    });

    test('one microsecond beyond either side, or a search ending beyond, is refused', () async {
      final SatelliteObserving sut = SatelliteObserving();
      expect(await look(sut, orbit, epoch.add(day + tick)), _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(await look(sut, orbit, epoch.subtract(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(await search(sut, orbit, epoch, epoch.add(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(await search(sut, orbit, epoch.subtract(day + tick), epoch),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
    });

    test('a track ends at the limit and names the earliest of the limits it met (D-08)', () async {
      final SatelliteObserving sut = SatelliteObserving();
      final CatalogueObservation<SatelliteTrack> open = await track(sut, orbit, epoch);
      expect(open.computation!.untilUtc, epoch.add(day));
      expect(open.computation!.horizon, SatelliteHorizon.elementAge);
      final CatalogueObservation<SatelliteTrack> late = await track(sut, orbit, epoch.add(const Duration(hours: 20)));
      expect(late.computation!.untilUtc, epoch.add(day));
      expect(late.computation!.horizon, SatelliteHorizon.elementAge);
      final DateTime earlier = epoch.add(const Duration(hours: 6));
      final CatalogueObservation<SatelliteTrack> asked = await track(sut, orbit, epoch, until: earlier);
      expect(asked.computation!.untilUtc, earlier);
      expect(asked.computation!.horizon, SatelliteHorizon.requested);
      // Beyond the day the start itself is refused, with no track.
      expect(await track(sut, orbit, epoch.add(day + tick)),
          _refused(CatalogueUnsupportedCause.orbitOutsideValidity));
    });

    test('another object with the same elements is refused', () async {
      final SatelliteObserving sut = SatelliteObserving();
      final SatelliteOrbitInput other = issOrbit(objectId: _id);
      expect(await look(sut, other, epoch), _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
      expect(await search(sut, other, epoch, epoch.add(const Duration(hours: 1))),
          _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
    });

    test('the station with another NORAD number in its solution is refused', () async {
      final SatelliteObserving sut = SatelliteObserving();
      for (final String solution in <String>['25545@${el['epochUtc']}', '255440@${el['epochUtc']}', 'case', '25544']) {
        expect(await look(sut, issOrbit(solutionId: solution), epoch),
            _refused(CatalogueUnsupportedCause.orbitAgeUnqualified),
            reason: solution);
      }
    });

    test('another source or schema keeps its own refusal', () async {
      final SatelliteObserving sut = SatelliteObserving();
      expect(await look(sut, issOrbit(source: 'elsewhere'), epoch),
          _refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(await look(sut, issOrbit(schemaVersion: 2), epoch),
          _refused(CatalogueUnsupportedCause.orbitSolutionRejected));
    });

    test('a deep-space or resonance element set for the station is refused', () async {
      final SatelliteObserving sut = SatelliteObserving();
      for (final String name in <String>['gps-28129', 'half-day-08195', 'synchronous-24208-always-above']) {
        final Map<String, dynamic> deep = named(name);
        final SatelliteOrbitInput input = issOrbit(elements: deep['elements'] as Map<String, dynamic>);
        final CatalogueObservation<CelestialPosition> answer = await sut.position(
            CatalogueObservationRequest(
                objectId: station,
                site: _site(deep['site'] as Map<String, dynamic>),
                instant: input.epoch,
                orbit: input),
            input,
            name: 'x',
            identity: _identity);
        expect(answer, _refused(CatalogueUnsupportedCause.orbitAgeUnqualified), reason: name);
      }
    });

    test('the class map stays empty and the provisional map holds the station alone', () {
      expect(SatelliteObserving.qualifiedElementAge, isEmpty);
      expect(SatelliteObserving.provisionalElementAge.keys, <String>[kIssObjectId]);
      expect(SatelliteObserving.provisionalElementAge[kIssObjectId], day);
      final SatelliteObserving sut = SatelliteObserving();
      for (final SatelliteOrbitClass c in SatelliteOrbitClass.values) {
        expect(sut.hasQualifiedElementAge(c), isFalse, reason: c.name);
      }
    });

    test('the identity-aware queries say true for the station in a near-Earth orbit only', () {
      final SatelliteObserving sut = SatelliteObserving();
      for (final SatelliteOrbitClass c in SatelliteOrbitClass.values) {
        final bool expected = c == SatelliteOrbitClass.nearEarth;
        expect(sut.hasElementAgeFor(station, c), expected, reason: c.name);
        expect(sut.isProvisionalFor(station, c), expected, reason: c.name);
        expect(sut.hasElementAgeFor(_id, c), isFalse, reason: 'other object ${c.name}');
        expect(sut.isProvisionalFor(_id, c), isFalse, reason: 'other object ${c.name}');
      }
    });

    test('the test-only injection carries no waiver, and a class entry wins over it', () async {
      final SatelliteObserving none = SatelliteObserving.withElementAge(const <SatelliteOrbitClass, Duration>{});
      expect(await look(none, orbit, epoch), _refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
      expect(none.hasElementAgeFor(station, SatelliteOrbitClass.nearEarth), isFalse);
      expect(none.isProvisionalFor(station, SatelliteOrbitClass.nearEarth), isFalse);
      final SatelliteObserving wide = SatelliteObserving.withElementAge(
          const <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: Duration(days: 5)});
      expect((await look(wide, orbit, epoch.add(const Duration(days: 3)))).computation, isNotNull);
      expect(wide.hasElementAgeFor(station, SatelliteOrbitClass.nearEarth), isTrue);
      expect(wide.isProvisionalFor(station, SatelliteOrbitClass.nearEarth), isFalse);
    });
  });
}

/// An unsupported answer with this cause and no computation.
Matcher _refused(CatalogueUnsupportedCause cause) => predicate<CatalogueObservation<Object?>>(
    (CatalogueObservation<Object?> answer) =>
        answer is CatalogueObservationUnsupported<Object?> && answer.cause == cause && answer.computation == null,
    'unsupported: ${cause.name}');

CatalogueObservingImpl _contract(SatelliteObserving satellites) => CatalogueObservingImpl(
      lookup: _OneSatellite(),
      events: _UnusedEvents(),
      positions: _UnusedPositions(),
      satellites: satellites,
    );

class _OneSatellite implements ICatalogLookup {
  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => CatalogResolved(
        object: CatalogObject(
          id: id,
          family: ObjectFamily.artificialSatellite,
          displayName: 'Synthetic satellite',
          recordVersion: 1,
          capabilities: ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
            for (final ObjectCapability capability in ObjectCapability.values)
              capability: const CapabilityUnsupported(reason: CapabilityAbsenceReason.notModelledYet),
          }),
        ),
        provenance: _identity,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unexpected ${invocation.memberName}');
}

class _UnusedEvents implements IQualifiedObservingEphemeris {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('planetary events must not be asked');
}

class _UnusedPositions implements IQualifiedAstroEngine {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('planetary positions must not be asked');
}
