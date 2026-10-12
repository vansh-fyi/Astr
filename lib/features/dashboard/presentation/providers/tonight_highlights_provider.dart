import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_selection_provider.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/observer_selection.dart';
import '../../domain/entities/tonight_highlights.dart';
import '../../domain/logic/highlights_logic.dart';

/// Tonight's highlights for the shared observer: the Moon and planets that
/// climb high enough while the sky is dark enough, brightest first
/// ([HighlightsLogic]). A calculation failure is unavailable, never an empty
/// list that reads as "nothing to see".
final FutureProvider<DataEnvelope<TonightHighlights>> tonightHighlightsProvider =
    FutureProvider<DataEnvelope<TonightHighlights>>((Ref ref) async {
  final ObserverSelection selection = await ref.watch(observerSelectionProvider.future);
  final ObservingNight night = selection.night;
  if (night is! NightInterval) {
    return const DataEnvelope<TonightHighlights>(
        availability: Availability.available, payload: TonightHighlights.noDarkSky());
  }

  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  final IAstroEngine engine = ref.watch(astroEngineProvider);
  final double lat = selection.location.latitude;
  final double long = selection.location.longitude;
  final DateTime start = night.start.toUtc();
  final Duration duration = night.end.difference(night.start);

  try {
    Future<List<GraphPoint>> curve(CelestialBody body) => ephemeris.calculateAltitudeTrajectory(
        body: body, startTime: start, lat: lat, long: long, duration: duration);

    final List<GraphPoint> sun = await curve(CelestialBody.sun);
    final List<double> sunAltitudes = <double>[for (final GraphPoint p in sun) p.value];
    final List<int> dark = HighlightsLogic.darkSamples(sunAltitudes);
    if (dark.isEmpty) {
      return const DataEnvelope<TonightHighlights>(
          availability: Availability.available, payload: TonightHighlights.noDarkSky());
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
      if (seen == null) {
        return const DataEnvelope<TonightHighlights>.failed(FailureReason.providerUnavailable,
            message: 'Positions unavailable');
      }
      found.add(TonightHighlight(
          body: peak.key, time: peak.value.time, altitude: peak.value.altitude, magnitude: seen.magnitude));
    }

    return DataEnvelope<TonightHighlights>(
      availability: Availability.available,
      payload: TonightHighlights(
          windowStart: times[dark.first], windowEnd: times[dark.last], items: HighlightsLogic.rank(found)),
    );
  } catch (_) {
    return const DataEnvelope<TonightHighlights>.failed(FailureReason.providerUnavailable,
        message: 'Positions unavailable');
  }
});
