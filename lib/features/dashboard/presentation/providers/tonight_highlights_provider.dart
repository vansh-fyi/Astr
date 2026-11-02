import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/tonight_highlights.dart';
import '../../domain/logic/highlights_logic.dart';
import 'home_facts_provider.dart';
import 'sky_verdict_provider.dart';

/// The highlights' identity: the place and the observing frame. Minute ticks,
/// display names and the weather do not change it.
final Provider<ObserverInputKey?> tonightHighlightsInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'tonight-highlights-v1', instant: observingFrameDate(observer));
});

/// Tonight's highlights for the current key: the Moon and planets that climb
/// high enough while the sky is dark enough, brightest first
/// ([HighlightsLogic]). Astronomy only: it reads the shared observer and its
/// keyed night and never waits for the weather.
///
/// A ready value is a computed answer, including an empty feed or a sky that
/// never gets dark. A calculation failure is a failure, never an empty list
/// that reads as "nothing to see".
final FutureProvider<CurrentInput<TonightHighlights>> tonightHighlightsResultProvider =
    FutureProvider<CurrentInput<TonightHighlights>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(tonightHighlightsInputKeyProvider);
  if (key == null) return const CurrentInput<TonightHighlights>.pending(null);
  CurrentInput<TonightHighlights> unavailable(Object? error) => CurrentInput<TonightHighlights>.failed(
      key, error ?? const CalculationFailure('Positions unavailable'),
      availability: Availability.unavailable, reason: FailureReason.providerUnavailable);

  final CurrentInput<ObservingNight> observing = await ref.watch(observingNightResultProvider.future);
  final ObserverInputKey? nightKey = observing.key;
  if (nightKey == null ||
      nightKey.latitude != key.latitude ||
      nightKey.longitude != key.longitude ||
      nightKey.instant != key.instant) {
    return CurrentInput<TonightHighlights>.pending(key);
  }
  final ObservingNight? night = observing.value;
  if (night == null) return unavailable(const CalculationFailure('Night unavailable'));
  if (night is! NightInterval) {
    return CurrentInput<TonightHighlights>.ready(key, const TonightHighlights.noDarkSky(),
        availability: Availability.available);
  }

  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  final IAstroEngine engine = ref.watch(astroEngineProvider);
  final double lat = key.latitude;
  final double long = key.longitude;
  final DateTime start = night.start.toUtc();
  final Duration duration = night.end.difference(night.start);

  try {
    Future<List<GraphPoint>> curve(CelestialBody body) => ephemeris.calculateAltitudeTrajectory(
        body: body, startTime: start, lat: lat, long: long, duration: duration);

    final List<GraphPoint> sun = await curve(CelestialBody.sun);
    final List<double> sunAltitudes = <double>[for (final GraphPoint p in sun) p.value];
    final List<int> dark = HighlightsLogic.darkSamples(sunAltitudes);
    if (dark.isEmpty) {
      return CurrentInput<TonightHighlights>.ready(key, const TonightHighlights.noDarkSky(),
          availability: Availability.available);
    }

    final Map<CelestialBody, List<double>> altitudes = <CelestialBody, List<double>>{
      for (final CelestialBody body in HighlightsLogic.candidates)
        body: <double>[for (final GraphPoint p in await curve(body)) p.value],
    };
    final List<DateTime> times = <DateTime>[for (final GraphPoint p in sun) p.time];
    final Map<CelestialBody, ({DateTime time, double altitude})> peaks =
        HighlightsLogic.peaks(times: times, sunAltitudes: sunAltitudes, altitudes: altitudes);

    final List<TonightHighlight> found = <TonightHighlight>[];
    for (final MapEntry<CelestialBody, ({DateTime time, double altitude})> peak in peaks.entries) {
      final Either<Failure, CelestialPosition> position =
          await engine.getPosition(body: peak.key, time: peak.value.time, latitude: lat, longitude: long);
      final CelestialPosition? seen = position.toNullable();
      if (seen == null) return unavailable(null);
      found.add(TonightHighlight(
          body: peak.key, time: peak.value.time, altitude: peak.value.altitude, magnitude: seen.magnitude));
    }

    return CurrentInput<TonightHighlights>.ready(
      key,
      TonightHighlights(windowStart: times[dark.first], windowEnd: times[dark.last], items: HighlightsLogic.rank(found)),
      availability: Availability.available,
    );
  } on Object catch (_) {
    return unavailable(null);
  }
});

/// The highlights for the current key. A same-night reload keeps the rows
/// quietly; a new place or night is pending in the same frame, so the previous
/// selection's rows never appear under it.
final Provider<CurrentInput<TonightHighlights>> tonightHighlightsStateProvider =
    Provider<CurrentInput<TonightHighlights>>((Ref ref) =>
        settledForKey(ref.watch(tonightHighlightsResultProvider), ref.watch(tonightHighlightsInputKeyProvider)));
