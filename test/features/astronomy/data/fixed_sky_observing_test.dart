// Time-dependent fixed-sky records through the three qualified entry points
// (position, day events, altitude curve) against an independent IAU SOFA
// reference with refraction off (docs/fixed-sky-qualification.md,
// scripts/ephemeris/generate_fixed_sky_reference.py), and the listed objects
// through the app's own event and graph providers.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/fixed_sky_astrometry.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/data/repositories/fixed_sky_seed_inputs.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../dashboard/presentation/providers/tonight_highlights_provider_test.dart' show Observer;

final Map<String, dynamic> _reference =
    jsonDecode(File('test/fixtures/ephemeris/fixed_sky_sofa_reference.json').readAsStringSync())
        as Map<String, dynamic>;

List<Map<String, dynamic>> _rows(String key) => (_reference[key] as List<dynamic>).cast<Map<String, dynamic>>();

double _number(Object? value) => (value! as num).toDouble();

double? _optional(Object? value) => value == null ? null : _number(value);

FixedSkyInput _record(String id) {
  final Map<String, dynamic> star = _rows('stars').firstWhere((Map<String, dynamic> s) => s['id'] == id);
  if (star['kind'] == 'centre') {
    return FixedSkyInput.stationary(
      raDegrees: _number(star['raDegrees']),
      decDegrees: _number(star['decDegrees']),
      sourceId: star['entry'] as String,
      source: 'OpenNGC v20260501; CC BY-SA 4.0',
    );
  }
  return FixedSkyInput(
    sourceId: star['kind'] == 'catalogue' ? 'HIP ${star['hip']}' : id,
    source: star['kind'] == 'catalogue' ? 'Hipparcos (CDS I/239); Credit: ESA' : 'Synthetic test record',
    raDegrees: _number(star['raDegrees']),
    decDegrees: _number(star['decDegrees']),
    epochJulianYear: _number(star['epochJulianYear']),
    properMotion: star['pmRaCosDecMasPerYear'] == null
        ? null
        : ProperMotion(
            raCosDecMasPerYear: _number(star['pmRaCosDecMasPerYear']),
            decMasPerYear: _number(star['pmDecMasPerYear']),
          ),
    parallaxMas: _optional(star['parallaxMas']),
    radialVelocityKmPerSecond: _optional(star['radialVelocityKmPerSecond']),
  );
}

AstronomyObserverSite _site(String id) {
  final Map<String, dynamic> site = _rows('sites').firstWhere((Map<String, dynamic> s) => s['id'] == id);
  return AstronomyObserverSite(
    latitudeDegrees: _number(site['latitude']),
    longitudeDegrees: _number(site['longitude']),
    timeZoneId: site['timeZone'] as String,
    verifiedHeight: VerifiedEllipsoidalHeight(metres: _number(site['heightMetres']), source: 'SOFA reference site'),
  );
}

/// Great-circle separation of two horizontal directions, arcseconds.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  const double d = math.pi / 180;
  final double h = math.pow(math.sin((altitude2 - altitude1) * d / 2), 2) +
      math.cos(altitude1 * d) * math.cos(altitude2 * d) * math.pow(math.sin((azimuth2 - azimuth1) * d / 2), 2);
  return 2 * math.asin(math.sqrt(h.clamp(0.0, 1.0))) / d * 3600;
}

T _computed<T>(AstronomyOutcome<T> outcome) => (outcome as AstronomyComputed<T>).value;

Matcher _invalid<T>() => isA<AstronomyFailure<T>>()
    .having((AstronomyFailure<T> f) => f.kind, 'kind', AstronomyFailureKind.invalidInput)
    .having((AstronomyFailure<T> f) => f.recoverable, 'recoverable', isFalse);

Matcher _unsupported<T>() => isA<AstronomyDateUnsupported<T>>()
    .having((AstronomyDateUnsupported<T> o) => o.limit, 'limit', AstronomyCoverageLimit.earthRotation);

/// The real service, holding each fixed-sky day until the test lets it answer.
class _HeldSky extends Fake implements IQualifiedObservingEphemeris, IFixedSkyObservingEphemeris {
  _HeldSky(this._inner);

  final JplObservingEphemeris _inner;
  final List<Completer<void>> held = <Completer<void>>[];
  final List<DateTime> asked = <DateTime>[];

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedSkyDailyEvents({
    required FixedSkyInput input,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    final Completer<void> gate = Completer<void>();
    held.add(gate);
    asked.add(instant);
    await gate.future;
    return _inner.fixedSkyDailyEvents(input: input, instant: instant, site: site);
  }
}

Future<void> _until(bool Function() done) async {
  for (int i = 0; i < 1000 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue, reason: 'the provider did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();
  late JplObservingEphemeris sut;
  late JplAstroEngine engine;
  late Map<String, CelestialObject> listed;

  setUpAll(() async {
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    sut = JplObservingEphemeris(loadKernel: () async => kernel);
    engine = JplAstroEngine(loadKernel: () async => kernel);
    listed = <String, CelestialObject>{
      for (final CelestialObject object
          in (await CatalogRepositoryImpl().getAllObjects()).getOrElse((Failure f) => fail(f.message)))
        object.id: object,
    };
  });

  Future<AstronomySkyPosition> position(FixedSkyInput input, DateTime instant, AstronomyObserverSite site) async =>
      _computed(await sut.fixedSkyPosition(input: input, instant: instant, site: site));

  Future<CelestialPosition> enginePosition(FixedSkyInput input, DateTime instant, AstronomyObserverSite site) async =>
      (await engine.getFixedSkyPositionForSite(input: input, name: input.sourceId, time: instant, site: site))
          .getOrElse((Failure failure) => fail(failure.message));

  group('independent SOFA reference', () {
    final double limit = _number((_reference['tolerance'] as Map<String, dynamic>)['separationArcsec']);

    test('every position agrees, and engine and ephemeris give the same direction', () async {
      final Map<String, double> worst = <String, double>{};
      for (final Map<String, dynamic> row in _rows('positions')) {
        final FixedSkyInput input = _record(row['star'] as String);
        final AstronomyObserverSite site = _site(row['site'] as String);
        final DateTime instant = DateTime.parse(row['utc'] as String);
        final CelestialPosition seen = await enginePosition(input, instant, site);
        final double separation = _separation(
            seen.altitude, seen.azimuth, _number(row['altitudeDegrees']), _number(row['azimuthDegrees']));
        final String star = row['star'] as String;
        worst[star] = math.max(separation, worst[star] ?? 0);
        final AstronomySkyPosition typed = await position(input, instant, site);
        expect((typed.altitudeDegrees, typed.azimuthDegrees), (seen.altitude, seen.azimuth));
      }
      // Printed so that the qualification record quotes a measured number.
      // ignore: avoid_print
      print('SOFA position separation, arcsec: $worst');
      expect(worst.length, _rows('stars').length);
      expect(worst.values.reduce(math.max), lessThanOrEqualTo(limit));
    });

    test('rise and set agree with the bisected reference roots', () async {
      final double seconds = _number((_reference['tolerance'] as Map<String, dynamic>)['eventSeconds']);
      double worst = 0;
      int compared = 0;
      for (final Map<String, dynamic> row in _rows('events')) {
        final DateTime start = DateTime.parse(row['startUtc'] as String);
        final AstronomyComputed<DailyAstronomyEvents> outcome = await sut.fixedSkyDailyEvents(
          input: _record(row['star'] as String),
          instant: start.add(const Duration(hours: 12)),
          site: _site(row['site'] as String),
        ) as AstronomyComputed<DailyAstronomyEvents>;
        final DailyAstronomyEvents day = outcome.value;
        final String why = '${row['star']} ${row['site']} ${row['startUtc']}';
        expect(day.startUtc, start, reason: why);
        expect(day.endUtc, DateTime.parse(row['endUtc'] as String), reason: why);
        expect(day.isComplete, isTrue, reason: why);
        expect(outcome.provenance.targetIdentity, AstronomyTargetIdentity.fixedDirection);
        final List<Map<String, dynamic>> expected = (row['crossings'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(day.crossings.map((AstronomyCrossing c) => c.kind.name), expected.map((Map<String, dynamic> c) => c['kind']),
            reason: why);
        for (int i = 0; i < expected.length; i++) {
          final double difference =
              day.crossings[i].utc.difference(DateTime.parse(expected[i]['utc'] as String)).inMicroseconds / 1e6;
          worst = math.max(worst, difference.abs());
          compared++;
        }
        if (expected.isEmpty) expect(day.wholeDayState, isNotNull, reason: why);
      }
      // ignore: avoid_print
      print('SOFA event difference, seconds: $worst over $compared crossings');
      expect(compared, greaterThan(40));
      expect(worst, lessThanOrEqualTo(seconds));
    });

    test('the curve samples agree, and each is the position at that instant', () async {
      final Map<String, dynamic> row = _reference['trajectory'] as Map<String, dynamic>;
      final FixedSkyInput input = _record(row['star'] as String);
      final AstronomyObserverSite site = _site(row['site'] as String);
      final AstronomyTrajectory curve = _computed(await sut.fixedSkyTrajectory(
        input: input,
        start: DateTime.parse(row['startUtc'] as String),
        end: DateTime.parse(row['endUtc'] as String),
        site: site,
      ));
      final List<Map<String, dynamic>> expected = (row['samples'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(curve.samples, hasLength(expected.length));
      for (int i = 0; i < expected.length; i++) {
        final AstronomyAltitudeSample sample = curve.samples[i];
        expect(sample.utc, DateTime.parse(expected[i]['utc'] as String));
        expect((sample.altitudeDegrees - _number(expected[i]['altitudeDegrees'])).abs() * 3600,
            lessThanOrEqualTo(limit));
        expect(sample.altitudeDegrees, (await position(input, sample.utc, site)).altitudeDegrees);
      }
    });
  });

  test('a late-epoch listed star moves about an arcminute from its stored direction', () async {
    final FixedSkyInput arcturus = _record('arcturus');
    final AstronomyObserverSite site = _site('greenwich');
    final DateTime instant = DateTime.utc(2027, 1, 16, 4);
    // The direction the app's object list stores for Arcturus.
    final CelestialPosition stored = (await engine.getDeepSkyPositionForSite(
            ra: 213.915, dec: 19.183, name: 'Arcturus', time: instant, site: site))
        .getOrElse((Failure failure) => fail(failure.message));
    final AstronomySkyPosition moved = await position(arcturus, instant, site);
    expect(
        _separation(moved.altitudeDegrees, moved.azimuthDegrees, stored.altitude, stored.azimuth), inExclusiveRange(40, 90));
    final DailyAstronomyEvents movedDay =
        _computed(await sut.fixedSkyDailyEvents(input: arcturus, instant: instant, site: site));
    final DailyAstronomyEvents storedDay =
        _computed(await sut.fixedDailyEvents(ra: 213.915, dec: 19.183, instant: instant, site: site));
    final Duration shift = movedDay.crossings.first.utc.difference(storedDay.crossings.first.utc).abs();
    expect(shift, greaterThan(const Duration(seconds: 1)));
  });

  test('a stationary record is exactly the stored-direction path', () async {
    const FixedSkyInput centre = FixedSkyInput.stationary(raDegrees: 10.68, decDegrees: 41.27);
    final AstronomyObserverSite site = _site('sydney');
    final DateTime start = DateTime.utc(2026, 10, 1, 10);
    final DateTime end = DateTime.utc(2026, 10, 1, 20);
    final AstronomyTrajectory sky =
        _computed(await sut.fixedSkyTrajectory(input: centre, start: start, end: end, site: site));
    final AstronomyTrajectory stored =
        _computed(await sut.fixedTrajectory(ra: 10.68, dec: 41.27, start: start, end: end, site: site));
    expect(sky.samples, stored.samples);
  });

  test('unmeasured motion, parallax and radial velocity are never assumed', () {
    FixedSkyDirection seen({double? parallax, double? radial, ProperMotion? motion}) => fixedSkyDirectionAt(
          FixedSkyInput(
            sourceId: 'synthetic',
            source: 'Synthetic test record',
            raDegrees: 100,
            decDegrees: 20,
            epochJulianYear: 1991.25,
            properMotion: motion,
            parallaxMas: parallax,
            radialVelocityKmPerSecond: radial,
          ),
          800000000,
          observerPositionKm: <double>[150000000, 0, 0],
        );
    const ProperMotion motion = ProperMotion(raCosDecMasPerYear: 1000, decMasPerYear: -1000);
    final FixedSkyDirection unknown = seen(motion: motion);
    expect(seen(motion: motion, parallax: 0), unknown);
    expect(seen(motion: motion, parallax: -3), unknown);
    expect(seen(motion: motion, radial: 500), unknown, reason: 'no distance, so no perspective change');
    expect(seen(motion: motion, parallax: 500), isNot(unknown));
    expect(seen(), (raDegrees: 100.0, decDegrees: 20.0));
  });

  test('the poles and the right ascension wrap stay finite and in range', () {
    for (final (double ra, double dec, double eastRate) in <(double, double, double)>[
      (0, 90, 5000),
      (123, -90, -5000),
      (359.9999, 0, 5000),
      (0, 0, -5000),
    ]) {
      final FixedSkyDirection seen = fixedSkyDirectionAt(
        FixedSkyInput(
          sourceId: 'synthetic',
          source: 'Synthetic test record',
          raDegrees: ra,
          decDegrees: dec,
          epochJulianYear: 1991.25,
          properMotion: ProperMotion(raCosDecMasPerYear: eastRate, decMasPerYear: 0),
        ),
        800000000,
        observerPositionKm: <double>[0, 0, 0],
      );
      expect(seen.raDegrees, inInclusiveRange(0, 360));
      expect(seen.decDegrees, inInclusiveRange(-90, 90));
      // About 34 years at 5 arcseconds a year is under 0.05 degrees.
      expect((seen.decDegrees - dec).abs(), lessThan(0.05));
    }
  });

  test('an invalid record is typed invalid input on every entry point', () async {
    final AstronomyObserverSite site = _site('greenwich');
    final DateTime instant = DateTime.utc(2026, 12, 19, 22);
    FixedSkyInput record({
      double ra = 10,
      double dec = 10,
      double epoch = 1991.25,
      ProperMotion? motion,
      double? parallax,
      double? radial,
    }) =>
        FixedSkyInput(
          sourceId: 'synthetic',
          source: 'Synthetic test record',
          raDegrees: ra,
          decDegrees: dec,
          epochJulianYear: epoch,
          properMotion: motion,
          parallaxMas: parallax,
          radialVelocityKmPerSecond: radial,
        );
    for (final FixedSkyInput bad in <FixedSkyInput>[
      record(ra: double.nan),
      record(ra: 361),
      record(dec: 90.1),
      record(epoch: double.nan),
      record(epoch: 0),
      record(motion: const ProperMotion(raCosDecMasPerYear: double.infinity, decMasPerYear: 0)),
      record(motion: const ProperMotion(raCosDecMasPerYear: 0, decMasPerYear: double.nan)),
      record(parallax: double.nan),
      record(parallax: 5000),
      record(radial: double.infinity),
    ]) {
      expect(await sut.fixedSkyPosition(input: bad, instant: instant, site: site), _invalid<AstronomySkyPosition>());
      expect(await sut.fixedSkyDailyEvents(input: bad, instant: instant, site: site),
          _invalid<DailyAstronomyEvents>());
      expect(await sut.fixedSkyTrajectory(input: bad, start: instant, end: instant, site: site),
          _invalid<AstronomyTrajectory>());
      final Either<Failure, CelestialPosition> seen =
          await engine.getFixedSkyPositionForSite(input: bad, name: 'bad', time: instant, site: site);
      expect(seen.isLeft(), isTrue);
      expect(() => fixedSkyDirectionAt(bad, 0, observerPositionKm: <double>[0, 0, 0]), throwsArgumentError);
    }
  });

  test('the Earth-rotation ceiling is exclusive on the record paths', () async {
    final AstronomyObserverSite site = _site('greenwich');
    final FixedSkyInput arcturus = _record('arcturus');
    // The end of the Earth-rotation data, or of the verified UTC-TAI table when
    // that comes first: read from the constants, never a literal date.
    final DateTime ceiling = JplOperationCoverage.rotationEndUtc.isBefore(LeapSeconds.verifiedUntil)
        ? JplOperationCoverage.rotationEndUtc
        : LeapSeconds.verifiedUntil;
    final DateTime last = ceiling.subtract(const Duration(microseconds: 1));
    expect(await sut.fixedSkyPosition(input: arcturus, instant: last, site: site),
        isA<AstronomyComputed<AstronomySkyPosition>>());
    expect(await sut.fixedSkyPosition(input: arcturus, instant: ceiling, site: site),
        _unsupported<AstronomySkyPosition>());
    expect(await sut.fixedSkyTrajectory(input: arcturus, start: last, end: ceiling, site: site),
        _unsupported<AstronomyTrajectory>());
    expect(
        await sut.fixedSkyDailyEvents(input: arcturus, instant: ceiling.add(const Duration(days: 2)), site: site),
        _unsupported<DailyAstronomyEvents>());
  });

  group('listed objects', () {
    ProviderContainer container(Observer observer, {IObservingEphemeris? ephemeris}) {
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => observer),
        // Only the kernel load is replaced: the app's own providers do the rest.
        if (ephemeris == null) jplObservingEphemerisProvider.overrideWithValue(sut),
        if (ephemeris != null) observingEphemerisProvider.overrideWithValue(ephemeris),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    Future<AstronomyOutcome<DailyAstronomyEvents>> providerDay(ProviderContainer scope, CelestialObject object) async {
      await scope.read(astrContextProvider.future);
      scope.listen<CurrentInput<ObjectEvents>>(objectEventsStateProvider(ObjectEventsKey(object)), (_, __) {});
      await _until(() => scope.read(objectEventsStateProvider(ObjectEventsKey(object))).value != null);
      return scope.read(objectEventsStateProvider(ObjectEventsKey(object))).value!.day;
    }

    test('records match listed stars by catalogue number and the bundled rows', () {
      final Map<String, dynamic> names =
          jsonDecode(File('assets/sky_map/star_names.json').readAsStringSync()) as Map<String, dynamic>;
      final ByteData rows = File('assets/sky_map/bright.bin').readAsBytesSync().buffer.asByteData();
      // Little-endian HIP, magnitude, right ascension and declination in
      // radians, proper motion and colour.
      final Map<int, int> offsets = <int, int>{
        for (int at = 0; at < rows.lengthInBytes; at += 28) rows.getUint32(at, Endian.little): at,
      };
      double field(int hip, int index) => rows.getFloat32(offsets[hip]! + 4 * index, Endian.little);

      final List<String> matched = <String>[];
      for (final CelestialObject object in listed.values) {
        final FixedSkyInput? record = fixedSkySeedInput(object);
        if (record == null) continue;
        matched.add(object.id);
        final int hip = int.parse(record.sourceId.replaceFirst('HIP ', ''));
        expect((names['$hip'] as List<dynamic>).first, object.name);
        expect(record.raDegrees, closeTo(field(hip, 2) * 180 / math.pi, 1e-6));
        expect(record.decDegrees, closeTo(field(hip, 3) * 180 / math.pi, 1e-6));
        expect(record.properMotion!.raCosDecMasPerYear, closeTo(field(hip, 4), 1e-3));
        expect(record.properMotion!.decMasPerYear, closeTo(field(hip, 5), 1e-3));
        expect((record.parallaxMas, record.radialVelocityKmPerSecond), (null, null));
        // At J2000 it is the object the list already names, to the rounding of
        // the stored direction.
        final FixedSkyDirection j2000 =
            fixedSkyDirectionAt(record, 0, observerPositionKm: <double>[0, 0, 0]);
        expect(_separation(j2000.decDegrees, j2000.raDegrees, object.dec!, object.ra!), lessThan(15),
            reason: object.id);
      }
      expect(matched, <String>[
        'sirius', 'canopus', 'arcturus', 'vega', 'capella',
        'rigel', 'procyon', 'betelgeuse', 'altair', 'aldebaran',
      ]);
      expect(
          fixedSkySeedInput(const CelestialObject(id: 'vega', name: 'Vega', type: CelestialType.star, iconPath: '')),
          isNull,
          reason: 'no stored direction stays no sky position');
    });

    for (final DateTime date in <DateTime>[
      DateTime.utc(2026, 10, 12, 9),
      DateTime.utc(2026, 12, 19, 9),
      DateTime.utc(2027, 1, 15, 9),
    ]) {
      test('a listed star uses its record in the event and graph providers on $date', () async {
        final CelestialObject arcturus = listed['arcturus']!;
        final Observer observer = Observer();
        final ProviderContainer scope = container(observer);
        await scope.read(astrContextProvider.future);
        observer.select(date: date);

        final AstronomyComputed<DailyAstronomyEvents> day =
            await providerDay(scope, arcturus) as AstronomyComputed<DailyAstronomyEvents>;
        final AstronomyObserverSite site = day.provenance.site!;
        expect(day.provenance.frame, startsWith('HIP 69673'));
        final DailyAstronomyEvents moved = _computed(
            await sut.fixedSkyDailyEvents(input: fixedSkySeedInput(arcturus)!, instant: date, site: site));
        final DailyAstronomyEvents stored = _computed(
            await sut.fixedDailyEvents(ra: arcturus.ra!, dec: arcturus.dec!, instant: date, site: site));
        expect(day.value.crossings.map((AstronomyCrossing c) => c.utc),
            moved.crossings.map((AstronomyCrossing c) => c.utc));
        // At this latitude the motion in right ascension and declination nearly
        // cancel at rise and add at set.
        final List<Duration> shifts = <Duration>[
          for (int i = 0; i < stored.crossings.length; i++)
            day.value.crossings[i].utc.difference(stored.crossings[i].utc).abs(),
        ];
        expect(shifts.reduce((Duration a, Duration b) => a > b ? a : b), greaterThan(const Duration(seconds: 3)));

        scope.listen<CurrentInput<VisibilityGraphData>>(visibilityGraphStateProvider(arcturus.id), (_, __) {});
        await _until(() => scope.read(visibilityGraphStateProvider(arcturus.id)).value != null);
        final VisibilityGraphData plot = scope.read(visibilityGraphStateProvider(arcturus.id)).value!;
        final DateTime start = plot.night!.start;
        final DateTime end = plot.night!.end;
        List<double> altitudes(AstronomyTrajectory curve) =>
            <double>[for (final AstronomyAltitudeSample s in curve.samples) s.altitudeDegrees];
        final List<double> plotted = <double>[for (final GraphPoint p in plot.objectCurve) p.value];
        expect(
            plotted,
            altitudes(_computed(await sut.fixedSkyTrajectory(
                input: fixedSkySeedInput(arcturus)!, start: start, end: end, site: site))));
        final List<double> static = altitudes(_computed(await sut.fixedTrajectory(
            ra: arcturus.ra!, dec: arcturus.dec!, start: start, end: end, site: site)));
        double largest = 0;
        for (int i = 0; i < plotted.length; i++) {
          largest = math.max(largest, (plotted[i] - static[i]).abs() * 3600);
        }
        expect(largest, greaterThan(20), reason: 'arcseconds from the stored direction');
      });
    }

    test('the deep-sky centres are the pinned OpenNGC rows', () {
      final List<Map<String, dynamic>> centres =
          _rows('stars').where((Map<String, dynamic> s) => s['kind'] == 'centre').toList();
      expect(centres.map((Map<String, dynamic> c) => c['id']), <String>['andromeda-galaxy', 'orion-nebula', 'pleiades']);
      for (final Map<String, dynamic> centre in centres) {
        final CelestialObject object = listed[centre['id']]!;
        // The list holds them to six decimal places.
        expect(object.ra, closeTo(_number(centre['raDegrees']), 1e-6), reason: object.id);
        expect(object.dec, closeTo(_number(centre['decDegrees']), 1e-6), reason: object.id);
      }
    });

    test('a deep-sky centre keeps its stored direction', () async {
      final CelestialObject andromeda = listed['andromeda-galaxy']!;
      expect(fixedSkySeedInput(andromeda), isNull);
      final Observer observer = Observer();
      final AstronomyComputed<DailyAstronomyEvents> day = await providerDay(container(observer), andromeda)
          as AstronomyComputed<DailyAstronomyEvents>;
      final DailyAstronomyEvents stored = _computed(await sut.fixedDailyEvents(
          ra: andromeda.ra!,
          dec: andromeda.dec!,
          instant: observer.state.requireValue.selectedDate,
          site: day.provenance.site!));
      expect(day.provenance.frame, startsWith('Fixed J2000 direction'));
      expect(day.value.crossings.map((AstronomyCrossing c) => c.utc),
          stored.crossings.map((AstronomyCrossing c) => c.utc));
    });

    test('a listed star past the Earth-rotation limit is a typed unsupported date', () async {
      final Observer observer = Observer();
      final ProviderContainer scope = container(observer);
      await scope.read(astrContextProvider.future);
      // A morning two days past the end: its whole local day is beyond the limit.
      observer.select(date: JplOperationCoverage.rotationEndUtc.add(const Duration(days: 2, hours: 9)));
      expect(await providerDay(scope, listed['arcturus']!), _unsupported<DailyAstronomyEvents>());
    });

    test('a late answer for a replaced date is never shown', () async {
      final CelestialObject arcturus = listed['arcturus']!;
      final _HeldSky held = _HeldSky(sut);
      final Observer observer = Observer();
      final ProviderContainer scope = container(observer, ephemeris: held);
      await scope.read(astrContextProvider.future);
      final List<ObjectEvents> shown = <ObjectEvents>[];
      scope.listen<CurrentInput<ObjectEvents>>(objectEventsStateProvider(ObjectEventsKey(arcturus)), (_, CurrentInput<ObjectEvents> next) {
        if (next.value != null) shown.add(next.value!);
      }, fireImmediately: true);
      await _until(() => held.held.length == 1);

      final DateTime later = DateTime.utc(2027, 1, 15, 9);
      observer.select(date: later);
      await _until(() => held.held.length == 2);
      // The first day answers last.
      held.held[1].complete();
      await _until(() => shown.isNotEmpty);
      held.held[0].complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(held.asked.last, later);
      for (final ObjectEvents events in <ObjectEvents>[
        ...shown,
        scope.read(objectEventsStateProvider(ObjectEventsKey(arcturus))).value!,
      ]) {
        expect(events.computed!.startUtc.isAfter(DateTime.utc(2027)), isTrue);
      }
    });
  });
}
