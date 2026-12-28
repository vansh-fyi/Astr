// JplAstroEngine on the bundled DE442s: magnitudes and the Moon's phase angle
// against Astronomy Engine (formula parity; different ephemerides), Moon
// illumination against CSPICE, and positions from the validated chain.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../../../scripts/ephemeris/validate_phase11_topocentric.dart' show positionErrorArcsec;

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/ephemeris/$name').readAsStringSync()) as Map<String, dynamic>;

T _right<T>(Either<Failure, T> result) => result.fold((Failure f) => throw StateError(f.message), (T v) => v);

Failure _left<T>(Either<Failure, T> result) =>
    result.fold((Failure f) => f, (_) => throw StateError('Expected failure'));

class _TestObserver extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async => AstrContext(
        selectedDate: DateTime.utc(2026, 7, 15, 20),
        location: const GeoLocation(latitude: 51.48, longitude: 0),
      );

  void select(GeoLocation location) {
    final AstrContext current = state.requireValue;
    state = AsyncData<AstrContext>(current.copyWith(location: location, generation: current.generation + 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  late JplAstroEngine sut;

  setUpAll(() async {
    tzdata.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
    sut = JplAstroEngine(loadKernel: () async => kernel);
  });

  test('bundled engine directions match CSPICE across the qualified position matrix', () async {
    final Map<String, dynamic> fixture = _fixture('phase11_topocentric_reference.json');
    final JplAstroEngine bundled = JplAstroEngine();
    final Map<int, CelestialBody> byId = <int, CelestialBody>{
      for (final CelestialBody body in CelestialBody.values) JplObservingEphemeris.naifId(body): body,
    };
    final Set<int> covered = <int>{};
    final Map<String, dynamic> tolerance = fixture['tolerance'] as Map<String, dynamic>;
    final Map<String, dynamic> rotation = fixture['earthOrientation'] as Map<String, dynamic>;
    for (final Map<String, dynamic> reference in (fixture['cases'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      final int naifId = reference['target'] as int;
      covered.add(naifId);
      final CelestialPosition actual = _right(await bundled.getPosition(
        body: byId[naifId]!,
        time: DateTime.parse(reference['utc'] as String),
        latitude: (reference['latitude'] as num).toDouble(),
        longitude: (reference['longitude'] as num).toDouble(),
      ));
      expect(actual.body, byId[naifId]);
      final Map<String, dynamic> epoch = rotation[reference['utc']] as Map<String, dynamic>;
      final num limit =
          tolerance[epoch['quality'] == 'measured' ? 'utcFallbackArcsec' : 'predictedComparisonArcsec'] as num;
      expect(positionErrorArcsec(reference, actual.altitude, actual.azimuth), lessThanOrEqualTo(limit),
          reason: '${reference['utc']} ${reference['site']} $naifId');
      expect(actual.provenance?.height, isA<AssumedEllipsoidalHeight>());
      final VerifiedEllipsoidalHeight verified = VerifiedEllipsoidalHeight(
        metres: (reference['heightMetres'] as num).toDouble(),
        source: 'Pinned CSPICE reference site',
      );
      final CelestialPosition atHeight = _right(await bundled.getPositionForSite(
        body: byId[naifId]!,
        time: actual.time,
        site: AstronomyObserverSite(
          latitudeDegrees: (reference['latitude'] as num).toDouble(),
          longitudeDegrees: (reference['longitude'] as num).toDouble(),
          timeZoneId: 'UTC',
          verifiedHeight: verified,
        ),
      ));
      final num verifiedLimit =
          tolerance[epoch['quality'] == 'measured' ? 'utcVerifiedHeightArcsec' : 'predictedComparisonArcsec'] as num;
      expect(positionErrorArcsec(reference, atHeight.altitude, atHeight.azimuth), lessThanOrEqualTo(verifiedLimit),
          reason: '${reference['utc']} ${reference['site']} $naifId at verified height');
      expect(atHeight.provenance?.height, verified);
    }
    expect(covered, byId.keys.toSet());
  });

  test('position and daily events use the same site, target, and frame provenance', () async {
    const VerifiedEllipsoidalHeight height = VerifiedEllipsoidalHeight(metres: 65, source: 'WGS84 survey');
    const AstronomyObserverSite site = AstronomyObserverSite(
      latitudeDegrees: 51.48,
      longitudeDegrees: 0,
      timeZoneId: 'Europe/London',
      verifiedHeight: height,
    );
    final DateTime utc = DateTime.utc(2026, 7, 15, 20);
    const CelestialBody body = CelestialBody.jupiter;
    final CelestialPosition position = _right(await sut.getPositionForSite(body: body, time: utc, site: site));
    final AstronomyOutcome<DailyAstronomyEvents> events =
        await JplObservingEphemeris(loadKernel: () async => kernel).dailyEvents(body: body, instant: utc, site: site);
    final AstronomyProvenance topocentric = position.provenance!;
    final AstronomyProvenance observing = (events as AstronomyComputed<DailyAstronomyEvents>).provenance;
    expect(topocentric.site, site);
    expect(topocentric.height, height);
    expect(topocentric.height?.datum, AstronomyHeightDatum.wgs84Ellipsoid);
    expect(topocentric.targetIdentity, AstronomyTargetIdentity.systemBarycentre);
    expect(topocentric.targetNaifId, 5);
    expect(topocentric.kernelSha256, BundledKernel.sha256);
    expect(observing.site, topocentric.site);
    expect(observing.height, topocentric.height);
    expect(observing.frame, topocentric.frame);
    expect(observing.timeSource, topocentric.timeSource);
    expect(observing.earthRotation, topocentric.earthRotation);
  });

  test('distinct eligibility for a qualified site, unsupported height, and invalid input', () async {
    final DateTime utc = DateTime.utc(2026, 7, 15);
    Future<Either<Failure, CelestialPosition>> position(AstronomyObserverSite site) =>
        sut.getPositionForSite(body: CelestialBody.moon, time: utc, site: site);

    const AstronomyObserverSite ground =
        AstronomyObserverSite(latitudeDegrees: 51.48, longitudeDegrees: 0, timeZoneId: 'Europe/London');
    final CelestialPosition fallback = _right(await position(ground));
    expect(fallback.provenance?.height, isA<AssumedEllipsoidalHeight>());
    expect(fallback.provenance?.height?.metres, 0);
    expect(fallback.provenance?.site?.verifiedHeight, isNull);
    expect(
        _left(await position(const AstronomyObserverSite(
          latitudeDegrees: 51.48,
          longitudeDegrees: 0,
          timeZoneId: 'Europe/London',
          isGroundSite: false,
        ))),
        isA<AstroVerifiedHeightRequiredFailure>());
    expect(
        _left(await position(const AstronomyObserverSite(
          latitudeDegrees: 51.48,
          longitudeDegrees: 0,
          timeZoneId: 'Europe/London',
          verifiedHeight: VerifiedEllipsoidalHeight(metres: 12000, source: 'WGS84 survey'),
        ))),
        isA<AstroCalculationFailure>()
            .having((AstroCalculationFailure failure) => failure.kind, 'kind', AstronomyFailureKind.invalidInput)
            .having((AstroCalculationFailure failure) => failure.recoverable, 'recoverable', isFalse));
    expect(
        _left(await position(
            const AstronomyObserverSite(latitudeDegrees: double.nan, longitudeDegrees: 0, timeZoneId: 'UTC'))),
        isA<AstroCalculationFailure>()
            .having((AstroCalculationFailure failure) => failure.kind, 'kind', AstronomyFailureKind.invalidInput));
  });

  test('topocentric end is JplOperationCoverage.rotationEndUtc; the geocentric phase goes on to the leap-second limit',
      () async {
    final DateTime cutoff = JplOperationCoverage.rotationEndUtc;
    const AstronomyObserverSite greenwich =
        AstronomyObserverSite(latitudeDegrees: 51.48, longitudeDegrees: 0, timeZoneId: 'Europe/London');
    final CelestialPosition lastSupported = _right(await sut.getPositionForSite(
      body: CelestialBody.moon,
      time: cutoff.subtract(const Duration(microseconds: 1)),
      site: greenwich,
    ));
    expect(lastSupported.provenance?.earthRotation, isNotNull);
    expect(
        _left(await sut.getPositionForSite(body: CelestialBody.moon, time: cutoff, site: greenwich)),
        isA<AstroDateUnsupportedFailure>().having(
          (AstroDateUnsupportedFailure failure) => failure.limit,
          'limit',
          AstronomyCoverageLimit.earthRotation,
        ));
    final Failure topocentric = _left(await sut.getPosition(
      body: CelestialBody.moon,
      time: cutoff,
      latitude: 51.48,
      longitude: 0,
    ));
    expect(
        topocentric,
        isA<AstroDateUnsupportedFailure>().having(
          (AstroDateUnsupportedFailure failure) => failure.limit,
          'limit',
          AstronomyCoverageLimit.earthRotation,
        ));
    final MoonPhaseInfo supported = _right(await sut.getMoonPhaseInfo(time: cutoff));
    expect(supported.illumination, inInclusiveRange(0, 1));
    expect(supported.provenance?.targetNaifId, 301);
    expect(supported.provenance?.site, isNull);
    expect(supported.provenance?.height, isNull);
    expect(supported.provenance?.earthRotation, isNull);
    final DateTime timeScaleEnd = LeapSeconds.verifiedUntil;
    final DateTime lastGeocentric = timeScaleEnd.subtract(const Duration(microseconds: 1));
    expect(_right(await sut.getMoonPhaseInfo(time: lastGeocentric)).illumination, inInclusiveRange(0, 1));
    for (final DateTime utc in <DateTime>[DateTime.utc(1971, 12, 31), timeScaleEnd]) {
      expect(
          _left(await sut.getMoonPhaseInfo(time: utc)),
          isA<AstroDateUnsupportedFailure>().having(
            (AstroDateUnsupportedFailure failure) => failure.limit,
            'limit',
            AstronomyCoverageLimit.utcTai,
          ));
    }
  });

  test('weather-grid MSL does not enter the astronomy height source', () async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(_TestObserver.new),
      observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
            availability: Availability.available,
            payload: ObserverElevation(
              metres: 4205,
              source: ElevationSource.weatherGrid,
              provenance: Provenance(provider: 'Open-Meteo grid', schemaVersion: 1),
            ),
          )),
    ]);
    addTearDown(container.dispose);
    final AstrContext context = await container.read(astrContextProvider.future);
    final ObserverElevation elevation = (await container.read(observerElevationProvider.future)).payload!;
    expect(elevation.metres, 4205);
    final AstronomyObserverSite site = container.read(astronomyObserverSiteProvider)!;
    expect(site.verifiedHeight, isNull);
    final CelestialPosition position =
        _right(await sut.getPositionForSite(body: CelestialBody.moon, time: context.selectedDate, site: site));
    expect(position.provenance?.height, isA<AssumedEllipsoidalHeight>());
  });

  test('the active provider uses the current site while geocentric phase and pending night stay independent', () async {
    const AstronomySiteCoordinates london = (latitude: 51.48, longitude: 0);
    const VerifiedEllipsoidalHeight lower = VerifiedEllipsoidalHeight(metres: 40, source: 'Local WGS84 survey');
    const VerifiedEllipsoidalHeight upper = VerifiedEllipsoidalHeight(metres: 4205, source: 'Local WGS84 survey');
    const VerifiedEllipsoidalHeight revised = VerifiedEllipsoidalHeight(metres: 4205, source: 'Revised WGS84 survey');
    final StateProvider<VerifiedEllipsoidalHeight?> londonHeight =
        StateProvider<VerifiedEllipsoidalHeight?>((Ref ref) => lower);
    final Completer<ObservingNight> night = Completer<ObservingNight>();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(_TestObserver.new),
      nightWindowProvider.overrideWith((Ref ref) => night.future),
      verifiedAstronomyHeightProvider(london).overrideWith((Ref ref) => ref.watch(londonHeight)),
    ]);
    addTearDown(container.dispose);

    final AstrContext original = await container.read(astrContextProvider.future);
    expect(container.read(nightWindowProvider).isLoading, isTrue);
    final IQualifiedAstroEngine engine = container.read(qualifiedAstroEngineProvider);
    expect(engine, same(container.read(astroEngineProvider)));
    final DateTime utc = original.selectedDate.toUtc();
    const JplOperationCoverage coverage = JplOperationCoverage();
    AstronomyObserverSite currentSite() => container.read(astronomyObserverSiteProvider)!;
    ObserverInputKey inputKeyFor(AstronomyObserverSite site) => ObserverInputKey.fromAstronomySite(
          site,
          model: 'phase-11-moon-position',
          effectiveHeight: coverage.effectiveHeight(site),
          instant: utc,
        );
    Future<CelestialPosition> position(AstronomyObserverSite site) async =>
        _right(await engine.getPositionForSite(body: CelestialBody.moon, time: utc, site: site));

    final ObserverInputKey phaseKey = container.read(moonPhaseInputKeyProvider)!;
    final CurrentInput<MoonPhaseInfo> phase = await container.read(moonPhaseResultProvider.future);
    expect(phase.value?.provenance?.earthRotation, isNull);
    expect(phase.value?.illumination, inInclusiveRange(0, 1));

    final AstronomyObserverSite firstSite = currentSite();
    expect(firstSite.timeZoneId, 'Europe/London');
    final ObserverInputKey firstKey = inputKeyFor(firstSite);
    final Future<CelestialPosition> firstRequest = position(firstSite);
    container.read(londonHeight.notifier).state = upper;
    final AstronomyObserverSite higherSite = currentSite();
    final ObserverInputKey higherKey = inputKeyFor(higherSite);
    final CelestialPosition first = await firstRequest;
    final CelestialPosition higher = await position(higherSite);
    expect(first.provenance?.height, lower);
    expect(higher.provenance?.height, upper);
    expect(higher.altitude, isNot(first.altitude));
    expect(higherKey.latitude, firstKey.latitude);
    expect(higherKey.longitude, firstKey.longitude);
    expect(higherKey, isNot(firstKey));
    final CurrentInput<CelestialPosition> pending =
        CurrentInput<CelestialPosition>.ready(firstKey, first).forKey(higherKey);
    expect(pending.key, higherKey);
    expect(pending.isLoading, isTrue);
    expect(pending.value, isNull);

    container.read(londonHeight.notifier).state = revised;
    final AstronomyObserverSite revisedSite = currentSite();
    final CelestialPosition revisedPosition = await position(revisedSite);
    expect(inputKeyFor(revisedSite), isNot(higherKey));
    expect(revisedPosition.altitude, higher.altitude);
    expect(revisedPosition.provenance?.height, revised);

    (container.read(astrContextProvider.notifier) as _TestObserver)
        .select(const GeoLocation(latitude: 28.6, longitude: 77.2));
    final AstronomyObserverSite moved = currentSite();
    expect((await container.read(astrContextProvider.future)).generation, original.generation + 1);
    expect(moved.timeZoneId, 'Asia/Kolkata');
    expect(moved.verifiedHeight, isNull);
    final CelestialPosition fallback = await position(moved);
    expect(fallback.provenance?.height, isA<AssumedEllipsoidalHeight>());
    expect(inputKeyFor(moved).astronomyHeight, fallback.provenance?.height);
    expect(container.read(moonPhaseInputKeyProvider), phaseKey);
    expect(await container.read(moonPhaseResultProvider.future), same(phase));
    expect(container.read(nightWindowProvider).isLoading, isTrue);
    expect(night.isCompleted, isFalse);
  });

  test('magnitudes and the Moon phase angle match Astronomy Engine', () async {
    final Map<String, dynamic> fixture = _fixture('magnitude_reference.json');
    final Map<String, dynamic> tolerance = fixture['tolerance'] as Map<String, dynamic>;
    final Map<int, CelestialBody> byId = <int, CelestialBody>{
      for (final CelestialBody b in CelestialBody.values) JplObservingEphemeris.naifId(b): b,
    };
    for (final dynamic c in fixture['cases'] as List<dynamic>) {
      final Map<String, dynamic> row = c as Map<String, dynamic>;
      final DateTime time = DateTime.parse(row['utc'] as String);
      final MoonPhaseInfo moon = _right(await sut.getMoonPhaseInfo(time: time));
      expect(moon.phaseAngle,
          closeTo((row['moonPhaseAngle'] as num).toDouble(), (tolerance['moonPhaseAngleDegrees'] as num).toDouble()),
          reason: '${row['utc']} phase');
      for (final dynamic b in row['bodies'] as List<dynamic>) {
        final Map<String, dynamic> body = b as Map<String, dynamic>;
        final CelestialPosition p =
            _right(await sut.getPosition(body: byId[body['target']]!, time: time, latitude: 51.48, longitude: 0));
        expect(p.magnitude, closeTo((body['magnitude'] as num).toDouble(), (tolerance['magnitude'] as num).toDouble()),
            reason: '${row['utc']} ${body['target']}');
      }
    }
  });

  test('Moon illumination matches CSPICE phaseq', () async {
    final Map<String, dynamic> fixture = _fixture('moon_illumination_reference.json');
    for (final dynamic c in fixture['cases'] as List<dynamic>) {
      final Map<String, dynamic> row = c as Map<String, dynamic>;
      final MoonPhaseInfo moon = _right(await sut.getMoonPhaseInfo(time: DateTime.parse(row['utc'] as String)));
      expect(moon.illumination, closeTo((row['illuminatedFraction'] as num).toDouble(), 1e-6));
    }
  });

  test('positions agree with the observing ephemeris; stars use the fixed path', () async {
    final DateTime time = DateTime.utc(2026, 7, 15, 20);
    final CelestialPosition jupiter =
        _right(await sut.getPosition(body: CelestialBody.jupiter, time: time, latitude: -33.86, longitude: 151.21));
    final AstronomyOutcome<AstronomyTrajectory> curve = await JplObservingEphemeris(loadKernel: () async => kernel)
        .altitudeTrajectory(
            body: CelestialBody.jupiter,
            start: time,
            end: time,
            site: const AstronomyObserverSite(
                latitudeDegrees: -33.86, longitudeDegrees: 151.21, timeZoneId: 'Australia/Sydney'));
    expect(jupiter.altitude,
        (curve as AstronomyComputed<AstronomyTrajectory>).value.samples.single.altitudeDegrees);
    final CelestialPosition vega = _right(await sut.getDeepSkyPosition(
        ra: 279.234735,
        dec: 38.783689,
        name: 'Vega',
        time: DateTime.utc(2026, 7, 15, 22),
        latitude: 51.48,
        longitude: 0));
    expect(vega.altitude, greaterThan(60));
  });

  test('a calculation failure is a typed failure, never a default value', () async {
    final JplAstroEngine broken = JplAstroEngine(loadKernel: () async => throw StateError('no kernel'));
    final Matcher loadFailure = isA<AstroCalculationFailure>()
        .having((AstroCalculationFailure failure) => failure.kind, 'kind', AstronomyFailureKind.kernelLoad)
        .having((AstroCalculationFailure failure) => failure.recoverable, 'recoverable', isTrue);
    expect(_left(await broken.getMoonPhaseInfo(time: DateTime.utc(2026))), loadFailure);
    expect(
        _left(await broken.getPosition(body: CelestialBody.moon, time: DateTime.utc(2026), latitude: 0, longitude: 0)),
        loadFailure);
  });

  test('a malformed kernel stays memoised; a recoverable failure is loaded again (WR-05)', () async {
    int malformedLoads = 0;
    final JplAstroEngine malformed = JplAstroEngine(loadKernel: () async {
      malformedLoads++;
      throw const FormatException('not an SPK file');
    });
    final Matcher finalFailure = isA<AstroCalculationFailure>()
        .having((AstroCalculationFailure failure) => failure.kind, 'kind', AstronomyFailureKind.kernelLoad)
        .having((AstroCalculationFailure failure) => failure.recoverable, 'recoverable', isFalse);
    for (int i = 0; i < 3; i++) {
      expect(_left(await malformed.getMoonPhaseInfo(time: DateTime.utc(2026))), finalFailure);
      expect(
          _left(await malformed.getPosition(
              body: CelestialBody.moon, time: DateTime.utc(2026), latitude: 0, longitude: 0)),
          finalFailure);
    }
    expect(malformedLoads, 1, reason: 'the malformed asset is read once, not per request');

    int temporaryLoads = 0;
    final JplAstroEngine temporary = JplAstroEngine(loadKernel: () async {
      temporaryLoads++;
      throw StateError('Temporary asset read failure');
    });
    await temporary.getMoonPhaseInfo(time: DateTime.utc(2026));
    await temporary.getMoonPhaseInfo(time: DateTime.utc(2026));
    expect(temporaryLoads, 2, reason: 'a recoverable failure is forgotten for the next request');
  });
}
