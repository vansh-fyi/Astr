import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/tonight_highlights.dart';
import '../../domain/logic/highlights_logic.dart';
import 'night_window_provider.dart';

/// The highlights' identity: the shared site night (the place, its IANA
/// zone, the effective WGS84 height and its source, and the observing frame).
/// Minute ticks, display names and the weather do not change it; a new
/// height or height source does (D-08).
final Provider<ObserverInputKey?> tonightHighlightsInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  return siteNightKey(observer, site, model: 'tonight-highlights-v2');
});

/// The words for an astronomy input the highlights could not use: the copy
/// contract's short words, kept with the typed reason in the availability.
Failure _highlightsFailure<T>(AstronomyOutcome<T> outcome) => switch (outcome) {
      AstronomyDateUnsupported<T>() => const CalculationFailure('Date not supported'),
      AstronomyVerifiedHeightRequired<T>() => const CalculationFailure('Needs verified height'),
      _ => const CalculationFailure('Positions unavailable'),
    };

/// Tonight's highlights for the current key: the Moon and planets that climb
/// high enough while the sky is dark enough, brightest first
/// ([HighlightsLogic]). Astronomy only: it reads Home's one qualified night
/// ([nightPlotResultProvider]), whole-night curves on the same site
/// ([IQualifiedObservingEphemeris.altitudeTrajectory]) and magnitudes from
/// the same site ([IQualifiedAstroEngine.getPositionForSite]), and never
/// waits for the weather.
///
/// A ready value is a computed answer, including an empty feed or a sky that
/// never gets dark. An unsupported date, a verified-height requirement and a
/// calculation failure are failures with their reason, never an empty list
/// that reads as "nothing to see". Curves that do not share the whole night's
/// samples are a failure, never padded or cut.
final FutureProvider<CurrentInput<TonightHighlights>> tonightHighlightsResultProvider =
    FutureProvider<CurrentInput<TonightHighlights>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(tonightHighlightsInputKeyProvider);
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) return CurrentInput<TonightHighlights>.pending(key);
  CurrentInput<TonightHighlights> unavailable<T>(AstronomyOutcome<T> outcome) => CurrentInput<TonightHighlights>.failed(
      key, _highlightsFailure(outcome),
      availability: availabilityOf(outcome), reason: FailureReason.providerUnavailable);
  CurrentInput<TonightHighlights> positionsUnavailable() => CurrentInput<TonightHighlights>.failed(
      key, const CalculationFailure('Positions unavailable'),
      availability: Availability.unavailable, reason: FailureReason.providerUnavailable);

  final CurrentInput<AstronomyOutcome<ObservingNight>> observing = await ref.watch(nightPlotResultProvider.future);
  if (observing.key != nightKey) return CurrentInput<TonightHighlights>.pending(key);
  final NightInterval night;
  switch (observing.value) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval interval):
      night = interval;
    case AstronomyComputed<ObservingNight>():
      return CurrentInput<TonightHighlights>.ready(key, const TonightHighlights.noDarkSky(),
          availability: Availability.available);
    case null:
      return CurrentInput<TonightHighlights>.pending(key);
    case final AstronomyOutcome<ObservingNight> other:
      return unavailable(other);
  }

  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  final IQualifiedAstroEngine engine = ref.watch(qualifiedAstroEngineProvider);

  try {
    final Map<CelestialBody, AstronomyTrajectory> curves = <CelestialBody, AstronomyTrajectory>{};
    for (final CelestialBody body in <CelestialBody>[CelestialBody.sun, ...HighlightsLogic.candidates]) {
      final AstronomyOutcome<AstronomyTrajectory> curve =
          await ephemeris.altitudeTrajectory(body: body, start: night.start, end: night.end, site: site);
      if (curve is! AstronomyComputed<AstronomyTrajectory>) return unavailable(curve);
      curves[body] = curve.value;
      // The Sun decides whether any other curve is needed.
      if (body == CelestialBody.sun &&
          HighlightsLogic.darkSamples(<double>[for (final AstronomyAltitudeSample p in curve.value.samples) p.altitudeDegrees])
              .isEmpty) {
        return CurrentInput<TonightHighlights>.ready(key, const TonightHighlights.noDarkSky(),
            availability: Availability.available);
      }
    }

    final AstronomyTrajectory sun = curves[CelestialBody.sun]!;
    final List<DateTime> times = <DateTime>[for (final AstronomyAltitudeSample p in sun.samples) p.utc];
    final Map<CelestialBody, List<double>> altitudes = <CelestialBody, List<double>>{};
    for (final CelestialBody body in HighlightsLogic.candidates) {
      final List<double>? values = altitudesAt(curves[body]!, times);
      if (values == null || curves[body]!.samples.length != times.length) return positionsUnavailable();
      altitudes[body] = values;
    }
    final List<double> sunAltitudes = <double>[for (final AstronomyAltitudeSample p in sun.samples) p.altitudeDegrees];
    if (sunAltitudes.any((double a) => !a.isFinite)) return positionsUnavailable();
    final List<int> dark = HighlightsLogic.darkSamples(sunAltitudes);
    final Map<CelestialBody, ({DateTime time, double altitude})> peaks =
        HighlightsLogic.peaks(times: times, sunAltitudes: sunAltitudes, altitudes: altitudes);

    final List<TonightHighlight> found = <TonightHighlight>[];
    for (final MapEntry<CelestialBody, ({DateTime time, double altitude})> peak in peaks.entries) {
      final Either<Failure, CelestialPosition> position =
          await engine.getPositionForSite(body: peak.key, time: peak.value.time, site: site);
      final CelestialPosition? seen = position.toNullable();
      if (seen == null) {
        final Failure? failure = position.getLeft().toNullable();
        return switch (failure) {
          AstroDateUnsupportedFailure(:final AstronomyCoverageLimit limit) =>
            unavailable(AstronomyDateUnsupported<CelestialPosition>(limit)),
          AstroVerifiedHeightRequiredFailure() => unavailable(const AstronomyVerifiedHeightRequired<CelestialPosition>()),
          _ => positionsUnavailable(),
        };
      }
      found.add(TonightHighlight(
          body: peak.key, time: peak.value.time, altitude: peak.value.altitude, magnitude: seen.magnitude));
    }

    return CurrentInput<TonightHighlights>.ready(
      key,
      TonightHighlights(windowStart: times[dark.first], windowEnd: times[dark.last], items: HighlightsLogic.rank(found)),
      availability: Availability.available,
    );
  } on Object catch (_) {
    return positionsUnavailable();
  }
});

/// The highlights for the current key. A same-night reload keeps the rows
/// quietly; a new place, night or height is pending in the same frame, so the
/// previous selection's rows never appear under it.
final Provider<CurrentInput<TonightHighlights>> tonightHighlightsStateProvider =
    Provider<CurrentInput<TonightHighlights>>((Ref ref) =>
        settledForKey(ref.watch(tonightHighlightsResultProvider), ref.watch(tonightHighlightsInputKeyProvider)));
