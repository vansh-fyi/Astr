// tonightHighlightsProvider over scripted curves: the dark span, peaks, the
// magnitude ranking, no night, and a failed position reported as unavailable.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_selection_provider.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_selection.dart';
import 'package:astr/features/dashboard/domain/entities/tonight_highlights.dart';
import 'package:astr/features/dashboard/presentation/providers/tonight_highlights_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

/// 18:00 to 06:00 UTC. The Sun is below -6 degrees from 19:00 to 05:00.
/// Venus peaks early, Jupiter late, Mars stays low, the Moon is down.
class ScriptedSky extends Fake implements IObservingEphemeris {
  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async =>
      <GraphPoint>[
        for (int m = 0; m <= duration.inMinutes; m += 15)
          GraphPoint(time: startTime.add(Duration(minutes: m)), value: _altitude(body, m / 60)),
      ];

  static double _altitude(CelestialBody body, double h) => switch (body) {
        CelestialBody.sun => h < 1 || h > 11 ? -3 : -30,
        CelestialBody.venus => 30 - 5 * h,
        CelestialBody.jupiter => 5 * h,
        CelestialBody.mars => 8,
        _ => -20,
      };
}

class FixedMagnitudes extends Fake implements IAstroEngine {
  FixedMagnitudes({this.fail = false});
  final bool fail;

  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async =>
      fail
          ? const Left<Failure, CelestialPosition>(CalculationFailure('no kernel'))
          : Right<Failure, CelestialPosition>(CelestialPosition(
              body: body,
              name: body.displayName,
              time: time,
              altitude: 0,
              azimuth: 0,
              distance: 1,
              magnitude: body == CelestialBody.venus ? -4.2 : -2.4));
}

void main() {
  final NightInterval tNight = NightInterval(
      civilDate: DateTime(2026, 10, 12), frameStart: DateTime.utc(2026, 10, 12, 6), frameEnd: DateTime.utc(2026, 10, 13, 6),
      start: DateTime.utc(2026, 10, 12, 18), end: DateTime.utc(2026, 10, 13, 6), hasSunset: true, hasSunrise: true);

  Future<DataEnvelope<TonightHighlights>> highlights({ObservingNight? night, bool fail = false}) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      observerSelectionProvider.overrideWith((Ref ref) async => ObserverSelection(
          context: AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 12), location: const GeoLocation(latitude: 30.3, longitude: 78)),
          night: night ?? tNight)),
      observingEphemerisProvider.overrideWithValue(ScriptedSky()),
      astroEngineProvider.overrideWithValue(FixedMagnitudes(fail: fail)),
    ]);
    addTearDown(container.dispose);
    return container.read(tonightHighlightsProvider.future);
  }

  test('ranks the bodies that climb high in the dark span, brightest first', () async {
    final TonightHighlights tonight = (await highlights()).payload!;
    expect(tonight.items.map((TonightHighlight h) => h.body), <CelestialBody>[CelestialBody.venus, CelestialBody.jupiter]);
    // Venus is highest at the start of the dark span, Jupiter at its end.
    expect(tonight.items.first.time, DateTime.utc(2026, 10, 12, 19));
    expect(tonight.items.last.time, DateTime.utc(2026, 10, 13, 5));
    expect(tonight.windowStart, DateTime.utc(2026, 10, 12, 19));
    expect(tonight.windowEnd, DateTime.utc(2026, 10, 13, 5));
  });

  test('no night means no dark sky, not an empty list', () async {
    final DataEnvelope<TonightHighlights> result = await highlights(
        night: NoNight(civilDate: DateTime(2026, 6, 21), frameStart: DateTime.utc(2026, 6, 21, 11), frameEnd: DateTime.utc(2026, 6, 22, 11)));
    expect(result.payload!.hasDarkSky, isFalse);
  });

  test('a failed position is unavailable, never an empty sky', () async {
    final DataEnvelope<TonightHighlights> result = await highlights(fail: true);
    expect(result.payload, isNull);
    expect(result.availability, Availability.unavailable);
    expect(result.message, 'Positions unavailable');
  });
}
