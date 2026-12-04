import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/services/visibility_service_impl.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/domain/services/i_visibility_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../visibility_fixtures.dart';
import 'visibility_service_test.mocks.dart';

@GenerateMocks(<Type>[IQualifiedObservingEphemeris])
void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
    provideDummy<AstronomyOutcome<AstronomyTrajectory>>(
      const AstronomyDateUnsupported<AstronomyTrajectory>(
          AstronomyCoverageLimit.kernel),
    );
  });

  late MockIQualifiedObservingEphemeris ephemeris;
  late FixedPhase phase;
  late IVisibilityService service;
  setUp(() {
    ephemeris = MockIQualifiedObservingEphemeris();
    phase = FixedPhase();
    service = VisibilityServiceImpl(ephemeris, phase);
  });

  void moonAltitude(double Function(int) altitude) =>
      when(ephemeris.altitudeTrajectory(
        body: CelestialBody.moon,
        start: night.start,
        end: night.end,
        site: site,
      )).thenAnswer((_) async => trajectory(301, altitude));

  test(
      'uses geometric Moon altitude weighted by independently qualified illumination',
      () async {
    moonAltitude((int i) => i == 0 ? -0.8 : 40);
    final List<GraphPoint> moon = (await service.moonCurve(
            site: site, start: night.start, end: night.end)
        as AstronomyComputed<List<GraphPoint>>)
        .value;
    expect(moon, hasLength(49));
    expect(moon.first.value, 0);
    expect(moon[1].value, 20);
    expect(phase.read, hasLength(48));
    expect(phase.read.last, night.end);
  });

  test(
      'withholds the Moon layer if a needed phase fails but still returns the object curve',
      () async {
    moonAltitude((_) => 40);
    phase.failAt = night.end;
    when(ephemeris.altitudeTrajectory(
            body: CelestialBody.mars,
            start: night.start,
            end: night.end,
            site: site))
        .thenAnswer((_) async => trajectory(4, (_) => 45));
    // The layer is drawn whole or not at all, and says it failed.
    expect(
        await service.moonCurve(site: site, start: night.start, end: night.end),
        isA<AstronomyFailure<List<GraphPoint>>>().having(
            (AstronomyFailure<List<GraphPoint>> f) => f.recoverable,
            'recoverable',
            isFalse));
    expect(
        await service.calculateVisibility(
            object: mars, site: site, night: night),
        isA<AstronomyComputed<List<GraphPoint>>>().having(
            (AstronomyComputed<List<GraphPoint>> c) => c.value,
            'curve',
            hasLength(49)));
  });

  test('only aligned object and Moon samples give optimal windows', () async {
    moonAltitude((_) => 40);
    final AstronomyComputed<List<GraphPoint>> layer = await service.moonCurve(
        site: site,
        start: night.start,
        end: night.end) as AstronomyComputed<List<GraphPoint>>;
    final List<GraphPoint> moon = layer.value;
    final VisibilityGraphData requiredPlot = VisibilityGraphData(
      objectCurve: <GraphPoint>[
        for (final GraphPoint point in moon)
          GraphPoint(time: point.time, value: 45)
      ],
      moonCurve: const <GraphPoint>[],
      optimalWindows: const <TimeRange>[],
    );
    expect(
        requiredPlot.withLayers(moonLayer: layer).optimalWindows.single.duration,
        const Duration(hours: 12));
    expect(
        requiredPlot
            .withLayers(
                moonLayer: AstronomyComputed<List<GraphPoint>>(
                    moon.reversed.toList(), layer.provenance))
            .optimalWindows,
        isEmpty);
  });
}
