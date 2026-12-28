// ISS viewing intervals (Phase 17, ISS-02 and ISS-03). The rules and the
// tolerances are in docs/catalogue-spec.md section 9, and were fixed before
// any comparison.
//
// The controls come from scripts/ephemeris/generate_iss_visibility_reference.py,
// which shares no code with the app. They are checks of a calculation, not
// observations of the sky. No element-age limit is measured, so every real
// element set here runs inside a test-only age window.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/geodetic_site.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/services/iss_pass_visibility.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../website/content/flutter/iss_visibility_example.dart';

const Map<SatelliteOrbitClass, Duration> _testAge = <SatelliteOrbitClass, Duration>{
  SatelliteOrbitClass.nearEarth: Duration(days: 30),
};

final ObjectId _id = ObjectId.parse('1FXT000000001');
const Provenance _identity = Provenance(provider: 'fixture', schemaVersion: 1);

final Map<String, dynamic> _fixture =
    jsonDecode(File('test/fixtures/ephemeris/iss_visibility.json').readAsStringSync()) as Map<String, dynamic>;

final Map<String, dynamic> _tolerance = _fixture['tolerance'] as Map<String, dynamic>;

double _number(Object? value) => (value! as num).toDouble();
double _allowed(String name) => _number(_tolerance[name]);

List<Map<String, dynamic>> _list(Object? value) => (value! as List<dynamic>).cast<Map<String, dynamic>>();

List<Map<String, dynamic>> _cases(String kind) =>
    _list(_fixture['cases']).where((Map<String, dynamic> c) => c['kind'] == kind).toList();

DateTime? _time(Object? value) => value == null ? null : DateTime.parse(value as String);

final SpkType2 _kernel = SpkType2.view(ByteData.sublistView(File(BundledKernel.asset).readAsBytesSync()));
final JplObservingEphemeris _sun = JplObservingEphemeris(loadKernel: () async => _kernel);

// --- Signals and orbit cases ---------------------------------------------

double Function(DateTime) _tents(Object? signal, DateTime origin) {
  final List<Map<String, dynamic>> parts = _list(signal);
  return (DateTime utc) {
    final double t = utc.difference(origin).inMicroseconds / 1e6;
    return parts
        .map((Map<String, dynamic> p) => _number(p['peak']) - _number(p['slope']) * (t - _number(p['at'])).abs())
        .reduce(math.max);
  };
}

List<double> _circular(Map<String, dynamic> o, double t) {
  final double u = (_number(o['argumentDegrees']) + _number(o['degreesPerSecond']) * t) * math.pi / 180;
  final double node = _number(o['nodeDegrees']) * math.pi / 180;
  final double i = _number(o['inclinationDegrees']) * math.pi / 180;
  final double r = _number(o['radiusKm']);
  return <double>[
    r * (math.cos(node) * math.cos(u) - math.sin(node) * math.sin(u) * math.cos(i)),
    r * (math.sin(node) * math.cos(u) + math.cos(node) * math.sin(u) * math.cos(i)),
    r * math.sin(u) * math.sin(i),
  ];
}

List<double> _sunAt(Map<String, dynamic> s, double t) {
  final double d = _number(s['declinationDegrees']) * math.pi / 180;
  final double l = (_number(s['longitudeDegrees']) + _number(s['longitudeDegreesPerSecond']) * t) * math.pi / 180;
  final double r = _number(s['distanceKm']);
  return <double>[r * math.cos(d) * math.cos(l), r * math.cos(d) * math.sin(l), r * math.sin(d)];
}

/// Altitude, azimuth and range of an Earth-fixed point from a WGS84 site.
SatelliteLook _lookFrom(Map<String, dynamic> site, List<double> point) {
  final double lat = _number(site['latitude']) * math.pi / 180;
  final double lon = _number(site['longitude']) * math.pi / 180;
  final List<double> at = geodeticToBodyFixed(
    latitudeDegrees: _number(site['latitude']),
    longitudeDegrees: _number(site['longitude']),
    ellipsoidHeightMetres: _number(site['heightMetres']),
    equatorialRadiusKm: 6378.137,
    flattening: 1 / 298.257223563,
  );
  final double x = point[0] - at[0];
  final double y = point[1] - at[1];
  final double z = point[2] - at[2];
  final double east = -math.sin(lon) * x + math.cos(lon) * y;
  final double north = -math.sin(lat) * math.cos(lon) * x - math.sin(lat) * math.sin(lon) * y + math.cos(lat) * z;
  final double up = math.cos(lat) * math.cos(lon) * x + math.cos(lat) * math.sin(lon) * y + math.sin(lat) * z;
  final double range = math.sqrt(x * x + y * y + z * z);
  return (
    altitude: math.asin(up / range) * 180 / math.pi,
    azimuth: (math.atan2(east, north) * 180 / math.pi + 360) % 360,
    rangeKm: range,
  );
}

/// The classification of one signals or orbit case by the app.
IssPass _run(Map<String, dynamic> c) {
  final Map<String, dynamic> window = c['window'] as Map<String, dynamic>;
  final DateTime from = _time(window['fromUtc'])!;
  double seconds(DateTime utc) => utc.difference(from).inMicroseconds / 1e6;

  final IssPassSignals? signals;
  final SatelliteLook Function(DateTime) station;
  if (c['kind'] == 'signals') {
    final Map<String, dynamic> s = c['station'] as Map<String, dynamic>;
    final double Function(DateTime) altitude = _tents(s['altitude'], from);
    station = (DateTime utc) => (
          altitude: altitude(utc),
          azimuth: (_number(s['azimuthAtStartDegrees']) + _number(s['azimuthPerSecond']) * seconds(utc)) % 360,
          rangeKm: 0,
        );
    signals = c['sunlit'] == null || c['sun'] == null
        ? null
        : (
            sunlitMarginDegrees: _tents(c['sunlit'], from),
            sunAltitudeDegrees: _tents(c['sun'], from),
            station: station,
          );
  } else {
    final Map<String, dynamic> observer = c['observer'] as Map<String, dynamic>;
    final Map<String, dynamic> orbit = c['orbit'] as Map<String, dynamic>;
    final Map<String, dynamic> sun = c['sun'] as Map<String, dynamic>;
    station = (DateTime utc) => _lookFrom(observer, _circular(orbit, seconds(utc)));
    signals = (
      sunlitMarginDegrees: (DateTime utc) =>
          IssPassVisibility.sunlitMarginDegrees(_circular(orbit, seconds(utc)), _sunAt(sun, seconds(utc))),
      sunAltitudeDegrees: (DateTime utc) => _lookFrom(observer, _sunAt(sun, seconds(utc))).altitude,
      station: station,
    );
  }

  final Map<String, dynamic> p = c['pass'] as Map<String, dynamic>;
  final DateTime? rise = _time(p['riseUtc']);
  final DateTime peak = _time(p['peakUtc'])!;
  final DateTime? set = _time(p['setUtc']);
  final GeometricPass pass = GeometricPass(
    riseUtc: rise,
    riseAzimuthDegrees: rise == null ? null : station(rise).azimuth,
    peakUtc: peak,
    peakAltitudeDegrees: _number(p['peakAltitudeDegrees']),
    peakAzimuthDegrees: station(peak).azimuth,
    setUtc: set,
    setAzimuthDegrees: set == null ? null : station(set).azimuth,
  );
  return IssPass(
    geometric: pass,
    visibility: IssPassVisibility.classify(pass, fromUtc: from, untilUtc: _time(window['untilUtc'])!, signals: signals),
  );
}

// --- Comparison -----------------------------------------------------------

final Map<String, double> _measured = <String, double>{};

void _within(String key, double value, double limit, String where) {
  _measured[key] = math.max(_measured[key] ?? 0, value);
  expect(value, lessThanOrEqualTo(limit), reason: '$key at $where');
}

void _expectVisibility(IssVisibility got, Map<String, dynamic> want, String group, String where) {
  final double seconds = _allowed(group == 'reference' ? 'referenceSeconds' : 'syntheticSeconds');
  final String name = switch (got) {
    IssLikelyVisible() => 'likely',
    IssNotLikelyVisible() => 'notLikely',
    IssVisibilityUnknown() => 'unknown',
  };
  expect(name, want['class'], reason: where);
  if (got is IssNotLikelyVisible) {
    expect(got.reasons.map((IssPassReason r) => r.name), want['reasons'], reason: where);
  }
  if (got is! IssLikelyVisible) return;
  final List<Map<String, dynamic>> expected = _list(want['intervals']);
  expect(got.intervals, hasLength(expected.length), reason: where);
  for (int i = 0; i < expected.length; i++) {
    final IssViewingInterval interval = got.intervals[i];
    void time(DateTime? actual, String key) {
      if (expected[i][key] == null) {
        expect(actual, isNull, reason: '$key $where');
        return;
      }
      expect(actual, isNotNull, reason: '$key $where');
      _within('$group interval seconds', actual!.difference(_time(expected[i][key])!).inMicroseconds.abs() / 1e6,
          seconds, '$key $where');
    }

    void angle(double? actual, String key, String tolerance) {
      if (expected[i][key] == null) {
        expect(actual, isNull, reason: '$key $where');
        return;
      }
      final double gap = ((actual! - _number(expected[i][key]) + 540) % 360 - 180).abs();
      _within('$group $tolerance', gap, _allowed(tolerance), '$key $where');
    }

    time(interval.startUtc, 'startUtc');
    time(interval.peakUtc, 'peakUtc');
    time(interval.endUtc, 'endUtc');
    angle(interval.peakAltitudeDegrees, 'peakAltitude', 'altitudeDegrees');
    angle(interval.startAzimuthDegrees, 'startAzimuth', 'azimuthDegrees');
    angle(interval.peakAzimuthDegrees, 'peakAzimuth', 'azimuthDegrees');
    angle(interval.endAzimuthDegrees, 'endAzimuth', 'azimuthDegrees');
  }
}

// --- Real element sets ----------------------------------------------------

SatelliteOrbitInput _elements(Map<String, dynamic> el) => SatelliteOrbitInput(
      objectId: _id,
      source: 'celestrak-gp',
      solutionId: 'case',
      schemaVersion: 1,
      epoch: DateTime.parse(el['epochUtc'] as String),
      fetchedAt: DateTime.utc(2026, 12, 19),
      elements: SatelliteMeanElements(
        meanMotionRevolutionsPerDay: _number(el['meanMotion']),
        eccentricity: _number(el['eccentricity']),
        inclinationDegrees: _number(el['inclination']),
        ascendingNodeDegrees: _number(el['ascendingNode']),
        argumentOfPericenterDegrees: _number(el['argumentOfPericenter']),
        meanAnomalyDegrees: _number(el['meanAnomaly']),
        bstar: _number(el['bstar']),
      ),
    );

AstronomyObserverSite _site(Map<String, dynamic> m) => AstronomyObserverSite(
      latitudeDegrees: _number(m['latitude']),
      longitudeDegrees: _number(m['longitude']),
      timeZoneId: 'UTC',
      verifiedHeight: VerifiedEllipsoidalHeight(metres: _number(m['heightMetres']), source: 'reference site'),
    );

CatalogueObservationRequest _request(Map<String, dynamic> reference, {DateTime? from, DateTime? until}) {
  final Map<String, dynamic> window = reference['window'] as Map<String, dynamic>;
  return CatalogueObservationRequest(
    objectId: _id,
    site: _site(reference['observer'] as Map<String, dynamic>),
    instant: from ?? _time(window['fromUtc'])!,
    until: until ?? _time(window['untilUtc']),
  );
}

/// A Sun that is refused, is not a number (NaN) or throws (null).
final class _FakeSun implements ISunObservingEphemeris {
  _FakeSun(this.outcome);

  _FakeSun.answering(double? value)
      : outcome = AstronomyComputed<AstronomySunSighting Function(DateTime)>(
          (DateTime utc) => value == null
              ? throw StateError('No Sun')
              : (altitudeDegrees: value, azimuthDegrees: value, rangeKm: value),
          const AstronomyProvenance(
              kernelSha256: 'none',
              timeSource: 'none',
              frame: 'none',
              targetIdentity: AstronomyTargetIdentity.bodyCentre),
        );

  final AstronomyOutcome<AstronomySunSighting Function(DateTime)> outcome;
  int asked = 0;

  @override
  Future<AstronomyOutcome<AstronomySunSighting Function(DateTime)>> sunOver({
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    asked++;
    return outcome;
  }
}

void main() {
  // Printed for the record in docs/catalogue-spec.md.
  tearDownAll(() => debugPrint('Largest differences: ${jsonEncode(_measured)}'));

  group('the vectors shared with the web port', () {
    for (final Map<String, dynamic> c in <Map<String, dynamic>>[..._cases('signals'), ..._cases('orbit')]) {
      test('${c['key']}: ${c['label']}', () {
        final IssPass pass = _run(c);
        _expectVisibility(pass.visibility, c['expected'] as Map<String, dynamic>, 'synthetic', c['key'] as String);

        final IssPassReading reading = readIssPass(pass);
        final Map<String, dynamic> want = c['reading'] as Map<String, dynamic>;
        expect(<Map<String, Object?>>[
          for (final IssValue v in reading.values) <String, Object?>{'label': v.label, 'value': v.value},
        ], want['values']);
        expect(reading.note, want['note']);
      });
    }
  });

  group('SGP4 geometry and the DE442s Sun against the independent chain', () {
    final IssPassVisibility sut =
        IssPassVisibility(geometry: SatelliteObserving.withElementAge(_testAge), sun: _sun);

    for (final Map<String, dynamic> reference in _list(_fixture['reference'])) {
      test('${reference['key']}: every pass is classified and timed as the reference', () async {
        final SatelliteOrbitInput orbit = _elements(reference['elements'] as Map<String, dynamic>);
        final CatalogueObservation<IssPredictions> answer =
            await sut.predictions(_request(reference), orbit, identity: _identity);
        final List<IssPass> passes = answer.computation!.passes;
        final List<Map<String, dynamic>> expected = _list(reference['expected']);
        expect(passes, hasLength(expected.length));
        for (int i = 0; i < passes.length; i++) {
          _expectVisibility(passes[i].visibility, expected[i], 'reference', '${reference['key']} pass $i');
        }
      });

      test('${reference['key']}: station and Sun are on the same Earth-fixed axes', () async {
        final SatelliteOrbitInput orbit = _elements(reference['elements'] as Map<String, dynamic>);
        final CatalogueObservationRequest request = _request(reference);
        final CatalogueObservation<SatelliteTrack> answer = await SatelliteObserving.withElementAge(_testAge)
            .track(request, orbit, identity: _identity);
        final SatelliteTrack track = answer.computation!;
        for (final Map<String, dynamic> sample in _list(reference['samples'])) {
          final DateTime at = _time(sample['utc'])!;
          final List<double> station = track.positionKm(at);
          final List<double> wantStation = (sample['stationKm'] as List<dynamic>).map(_number).toList();
          _within('station km',
              math.sqrt(<int>[0, 1, 2].fold<double>(0, (double s, int i) => s + math.pow(station[i] - wantStation[i], 2))),
              _allowed('stationKm'), '$at');

          final AstronomyOutcome<AstronomySunSighting Function(DateTime)> outcome =
              await _sun.sunOver(start: at, end: at, site: request.site);
          final AstronomySunSighting seen =
              (outcome as AstronomyComputed<AstronomySunSighting Function(DateTime)>).value(at);
          final List<double> sun = IssPassVisibility.earthFixedKm(
            observerKm: track.observerKm,
            site: request.site,
            altitudeDegrees: seen.altitudeDegrees,
            azimuthDegrees: seen.azimuthDegrees,
            rangeKm: seen.rangeKm,
          );
          final List<double> wantSun = (sample['sunKm'] as List<dynamic>).map(_number).toList();
          double dot(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
          final double angle =
              math.acos((dot(sun, wantSun) / math.sqrt(dot(sun, sun) * dot(wantSun, wantSun))).clamp(-1.0, 1.0));
          _within('Sun direction degrees', angle * 180 / math.pi, _allowed('sunDirectionDegrees'), '$at');
        }
      });
    }

    test('an object that is not the station is still refused as shipped: no class has an element age', () async {
      final Map<String, dynamic> reference = _list(_fixture['reference']).first;
      final CatalogueObservation<IssPredictions> answer =
          await IssPassVisibility(geometry: SatelliteObserving(), sun: _sun).predictions(
              _request(reference), _elements(reference['elements'] as Map<String, dynamic>),
              identity: _identity);
      expect(answer.computation, isNull);
      expect((answer as CatalogueObservationUnsupported<IssPredictions>).cause,
          CatalogueUnsupportedCause.orbitAgeUnqualified);
    });
  });

  group('how far predictions reach (D-08)', () {
    final Map<String, dynamic> reference =
        _list(_fixture['reference']).firstWhere((Map<String, dynamic> c) => c['key'] == 'synthetic-greenwich');
    final SatelliteOrbitInput orbit = _elements(reference['elements'] as Map<String, dynamic>);
    final DateTime epoch = orbit.epoch;
    final DateTime from = epoch.add(const Duration(days: 1));
    const Duration tick = Duration(microseconds: 1);

    IssPassVisibility sut({Duration age = const Duration(days: 30), DateTime? rotationEnd}) => IssPassVisibility(
          geometry: SatelliteObserving.withElementAge(<SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: age},
              coverage: JplOperationCoverage(rotationEndUtc: rotationEnd)),
          sun: _sun,
        );

    CatalogueObservationRequest ask(DateTime at, {DateTime? until}) => CatalogueObservationRequest(
          objectId: _id,
          site: _site(reference['observer'] as Map<String, dynamic>),
          instant: at,
          until: until,
        );

    Future<IssPredictions> window(IssPassVisibility service, DateTime at, {DateTime? until}) async =>
        (await service.predictions(ask(at, until: until), orbit, identity: _identity)).computation!;

    Future<void> endsAt(IssPassVisibility service, DateTime bound, SatelliteHorizon limit) async {
      final IssPredictions open = await window(service, from);
      expect((open.untilUtc, open.horizon), (bound, limit));
      final IssPredictions inside = await window(service, from, until: bound.subtract(tick));
      expect((inside.untilUtc, inside.horizon), (bound.subtract(tick), SatelliteHorizon.requested));
      final IssPredictions exact = await window(service, from, until: bound);
      expect((exact.untilUtc, exact.horizon), (bound, limit));
      final IssPredictions beyond = await window(service, from, until: bound.add(tick));
      expect((beyond.untilUtc, beyond.horizon), (bound, limit));
    }

    test('ten days when nothing ends it sooner', () async {
      await endsAt(sut(), from.add(const Duration(days: 10)), SatelliteHorizon.searchCap);
    });

    test('the element-age limit, inclusive, and no start beyond it', () async {
      final IssPassVisibility service = sut(age: const Duration(days: 3));
      final DateTime bound = epoch.add(const Duration(days: 3));
      await endsAt(service, bound, SatelliteHorizon.elementAge);
      expect((await window(service, bound)).untilUtc, bound);
      final CatalogueObservation<IssPredictions> late =
          await service.predictions(ask(bound.add(tick)), orbit, identity: _identity);
      expect((late as CatalogueObservationUnsupported<IssPredictions>).cause,
          CatalogueUnsupportedCause.orbitOutsideValidity);
    });

    test('the verified time coverage, whose end is excluded', () async {
      final DateTime rotationEnd = from.add(const Duration(days: 2));
      final IssPassVisibility service = sut(rotationEnd: rotationEnd);
      await endsAt(service, rotationEnd.subtract(tick), SatelliteHorizon.timeCoverage);
      final CatalogueObservation<IssPredictions> late =
          await service.predictions(ask(rotationEnd), orbit, identity: _identity);
      expect((late as CatalogueObservationNotComputed<IssPredictions>).outcome,
          isA<AstronomyDateUnsupported<IssPredictions>>());
    });

    test('a measured window with no pass is an answer, not a refusal', () async {
      final IssPredictions all = await window(sut(), from);
      final DateTime after = all.passes.first.geometric.setUtc!.add(const Duration(minutes: 1));
      final IssPredictions none = await window(sut(), after, until: after.add(const Duration(minutes: 5)));
      expect(none.passes, isEmpty);
      expect(none.untilUtc, after.add(const Duration(minutes: 5)));
    });

    test('a window that opens or closes during viewing gives no time it did not see', () async {
      final IssPredictions all = await window(sut(), from);
      final IssPass whole = all.passes.firstWhere((IssPass p) => p.visibility is IssLikelyVisible);
      final IssViewingInterval seen = (whole.visibility as IssLikelyVisible).intervals.single;
      final DateTime middle = seen.startUtc!.add(seen.endUtc!.difference(seen.startUtc!) ~/ 2);

      final IssPredictions opened = await window(sut(), middle, until: middle.add(const Duration(hours: 1)));
      final IssViewingInterval rest = (opened.passes.first.visibility as IssLikelyVisible).intervals.single;
      expect((rest.startUtc, rest.startAzimuthDegrees), (null, null));
      expect(rest.endUtc!.difference(seen.endUtc!).inMilliseconds.abs(), lessThanOrEqualTo(5));

      final IssPredictions closed = await window(sut(), from, until: middle);
      final IssViewingInterval begun = (closed.passes.last.visibility as IssLikelyVisible).intervals.single;
      expect((begun.endUtc, begun.endAzimuthDegrees), (null, null));
      expect(begun.startUtc!.difference(seen.startUtc!).inMilliseconds.abs(), lessThanOrEqualTo(5));
    });

    test('the last day of the verified coverage is still judged', () async {
      // The end of the verified coverage is JplOperationCoverage.rotationEndUtc,
      // or LeapSeconds.verifiedUntil when that comes first.
      final DateTime end = JplOperationCoverage.rotationEndUtc.isBefore(LeapSeconds.verifiedUntil)
          ? JplOperationCoverage.rotationEndUtc
          : LeapSeconds.verifiedUntil;
      final DateTime lastDay = end.subtract(const Duration(days: 1));
      final SatelliteOrbitInput late = _elements(<String, dynamic>{
        ...reference['elements'] as Map<String, dynamic>,
        'epochUtc': lastDay.toIso8601String(),
      });
      final IssPredictions answer = (await sut().predictions(ask(lastDay), late, identity: _identity)).computation!;
      expect((answer.untilUtc, answer.horizon), (end.subtract(tick), SatelliteHorizon.timeCoverage));
      expect(answer.passes, isNotEmpty);
      expect(answer.passes.where((IssPass p) => p.visibility is IssVisibilityUnknown), isEmpty);
    });
  });

  group('when the Sun cannot be had', () {
    final Map<String, dynamic> reference =
        _list(_fixture['reference']).firstWhere((Map<String, dynamic> c) => c['key'] == 'synthetic-sydney');
    final SatelliteOrbitInput orbit = _elements(reference['elements'] as Map<String, dynamic>);
    final SatelliteObserving geometry = SatelliteObserving.withElementAge(_testAge);

    for (final MapEntry<String, _FakeSun> fake in <String, _FakeSun>{
      'the engine does not support the date': _FakeSun(
          const AstronomyDateUnsupported<AstronomySunSighting Function(DateTime)>(AstronomyCoverageLimit.kernel)),
      'a value is not a number': _FakeSun.answering(double.nan),
      'an evaluation throws': _FakeSun.answering(null),
    }.entries) {
      test('${fake.key}: visibility is unknown and the geometry is unchanged', () async {
        final List<GeometricPass> plain =
            (await geometry.geometricPasses(_request(reference), orbit, identity: _identity)).computation!;
        final List<IssPass> passes = (await IssPassVisibility(geometry: geometry, sun: fake.value)
                .predictions(_request(reference), orbit, identity: _identity))
            .computation!
            .passes;
        expect(passes.map((IssPass p) => p.geometric), plain);
        for (final IssPass pass in passes) {
          expect(
              pass.visibility,
              pass.geometric.peakAltitudeDegrees < IssPassVisibility.minimumPeakAltitudeDegrees
                  ? const IssNotLikelyVisible(<IssPassReason>[IssPassReason.veryLow])
                  : const IssVisibilityUnknown());
        }
      });
    }

    test('the Sun is not asked about a pass under 10 degrees', () async {
      final _FakeSun sun = _FakeSun.answering(double.nan);
      final List<IssPass> passes = (await IssPassVisibility(geometry: geometry, sun: sun)
              .predictions(_request(reference), orbit, identity: _identity))
          .computation!
          .passes;
      expect(sun.asked, passes.where((IssPass p) => p.geometric.peakAltitudeDegrees >= 10).length);
    });
  });

  group('the example card', () {
    testWidgets('a likely pass reads its viewing times and that brightness is unknown', (WidgetTester tester) async {
      final Map<String, dynamic> c = _cases('orbit').first;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: IssPassExample(label: c['label'] as String, reading: readIssPass(_run(c))),
        ),
      ));
      expect(find.text('Viewing starts'), findsOneWidget);
      expect(find.textContaining('Brightness unknown'), findsOneWidget);
    });
  });
}
