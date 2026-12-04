import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/services/visibility_service_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../visibility_fixtures.dart';
import 'visibility_service_impl_test.mocks.dart';

@GenerateMocks(<Type>[IQualifiedObservingEphemeris])
void main() {
  const AstronomyDateUnsupported<AstronomyTrajectory> cutoff =
      AstronomyDateUnsupported<AstronomyTrajectory>(
          AstronomyCoverageLimit.earthRotation);
  setUpAll(() {
    tz_data.initializeTimeZones();
    provideDummy<AstronomyOutcome<AstronomyTrajectory>>(cutoff);
    provideDummy<AstronomyOutcome<DailyAstronomyEvents>>(
      const AstronomyDateUnsupported<DailyAstronomyEvents>(
          AstronomyCoverageLimit.earthRotation),
    );
  });

  late MockIQualifiedObservingEphemeris ephemeris;
  late VisibilityServiceImpl service;
  setUp(() {
    ephemeris = MockIQualifiedObservingEphemeris();
    service = VisibilityServiceImpl(ephemeris, FixedPhase());
  });

  void bodyCurve(AstronomyOutcome<AstronomyTrajectory> result) {
    when(ephemeris.altitudeTrajectory(
            body: CelestialBody.mars,
            start: night.start,
            end: night.end,
            site: site))
        .thenAnswer((_) async => result);
  }

  test('uses the captured site and both exact endpoints for a geometric curve',
      () async {
    bodyCurve(trajectory(4, (int i) => i == 0 ? -0.8 : 45));
    final AstronomyComputed<List<GraphPoint>> result = await service
            .calculateVisibility(object: mars, site: site, night: night)
        as AstronomyComputed<List<GraphPoint>>;
    expect(result.provenance.site, site);
    expect(result.value, hasLength(49));
    expect(result.value.first.time.isAtSameMomentAs(night.start), isTrue);
    expect(result.value.last.time.isAtSameMomentAs(night.end), isTrue);
    expect(result.value.first.value, -0.8);
    verify(ephemeris.altitudeTrajectory(
            body: CelestialBody.mars,
            start: night.start,
            end: night.end,
            site: site))
        .called(1);
    verifyNoMoreInteractions(ephemeris);
  });

  test('uses qualified J2000 direction for a fixed object', () async {
    const CelestialObject andromeda = CelestialObject(
        id: 'andromeda',
        name: 'Andromeda',
        type: CelestialType.galaxy,
        iconPath: '',
        ra: 10.68,
        dec: 41.27);
    when(ephemeris.fixedTrajectory(
            ra: 10.68,
            dec: 41.27,
            start: night.start,
            end: night.end,
            site: site))
        .thenAnswer((_) async => trajectory(null, (_) => 50));
    final AstronomyOutcome<List<GraphPoint>> result = await service
        .calculateVisibility(object: andromeda, site: site, night: night);
    expect(result, isA<AstronomyComputed<List<GraphPoint>>>());
    verify(ephemeris.fixedTrajectory(
            ra: 10.68,
            dec: 41.27,
            start: night.start,
            end: night.end,
            site: site))
        .called(1);
  });

  test('preserves a coverage cutoff and a recoverable load failure', () async {
    bodyCurve(cutoff);
    expect(
        await service.calculateVisibility(
            object: mars, site: site, night: night),
        isA<AstronomyDateUnsupported<List<GraphPoint>>>().having(
          (AstronomyDateUnsupported<List<GraphPoint>> value) => value.limit,
          'limit',
          AstronomyCoverageLimit.earthRotation,
        ));
    bodyCurve(const AstronomyFailure<AstronomyTrajectory>(
        AstronomyFailureKind.kernelLoad,
        recoverable: true));
    expect(
        await service.calculateVisibility(
            object: mars, site: site, night: night),
        isA<AstronomyFailure<List<GraphPoint>>>().having(
          (AstronomyFailure<List<GraphPoint>> value) => value.recoverable,
          'recoverable',
          isTrue,
        ));
  });

  test('rejects a shortened curve and preserves a computed empty curve',
      () async {
    bodyCurve(trajectory(4, (_) => 45,
        end: night.end.subtract(const Duration(minutes: 1))));
    expect(
        await service.calculateVisibility(
            object: mars, site: site, night: night),
        isA<AstronomyFailure<List<GraphPoint>>>());
    bodyCurve(trajectory(4, (_) => 0, empty: true));
    expect(
        await service.calculateVisibility(
            object: mars, site: site, night: night),
        isA<AstronomyComputed<List<GraphPoint>>>().having(
            (AstronomyComputed<List<GraphPoint>> data) => data.value,
            'curve',
            isEmpty));
  });

  test(
      'retains exact certified sibling events and rejects times outside the plot',
      () async {
    final DateTime firstDate = DateTime.utc(2026, 10, 12);
    final DateTime secondDate = DateTime.utc(2026, 10, 13);
    final AstronomyCrossing rise = AstronomyCrossing(AstronomyCrossingKind.rise,
        secondDate.add(const Duration(seconds: 31)));
    final AstronomyCrossing after = AstronomyCrossing(
        AstronomyCrossingKind.rise, night.end.add(const Duration(seconds: 1)));
    const AstronomyEventIndeterminate missing =
        AstronomyEventIndeterminate(AstronomyEventUncertainty.invalidSample);
    when(ephemeris.dailyEvents(
            body: CelestialBody.moon, instant: secondDate, site: site))
        .thenAnswer(
      (_) async => AstronomyComputed<DailyAstronomyEvents>(
          DailyAstronomyEvents(
            startUtc: secondDate,
            endUtc: secondDate.add(const Duration(days: 1)),
            crossings: <AstronomyCrossing>[rise, after],
            rise: AstronomyEventCrossings(<AstronomyCrossing>[rise, after]),
            set: missing,
            limitation: missing,
          ),
          provenance(301)),
    );
    when(ephemeris.dailyEvents(
            body: CelestialBody.moon, instant: firstDate, site: site))
        .thenAnswer((_) async =>
            const AstronomyDateUnsupported<DailyAstronomyEvents>(
                AstronomyCoverageLimit.kernel));
    final VisibilityEventLayer unsupported = await service.certifiedEvents(
        body: CelestialBody.moon,
        instant: firstDate,
        site: site,
        start: night.start,
        end: night.end);
    final VisibilityEventLayer partial = await service.certifiedEvents(
        body: CelestialBody.moon,
        instant: secondDate,
        site: site,
        start: night.start,
        end: night.end);
    expect(unsupported.crossings, isEmpty);
    expect(
        unsupported.day, isA<AstronomyDateUnsupported<DailyAstronomyEvents>>());
    expect(partial.crossings, <AstronomyCrossing>[rise]);
    expect((partial.day as AstronomyComputed<DailyAstronomyEvents>).value.set,
        missing);
  });
}
