import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observing_night_date.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/weather_forecast.dart';

// Home's one observing night (D-08, D-09, D-11, D-13). Every Home night
// consumer (the Conditions graph, the sky verdict, the night facts, the Prime
// View, the highlights and the shared observer selection) reads this typed
// night on the shared site, so no two regions can disagree about the night,
// the place, the time zone or the effective height. This file sits below
// every other Home provider: it reads only the observer, the site and the
// qualified boundary, so no provider here can wait on its own consumers.

/// The local noon-to-noon frame holding the observer's selected time, as the
/// UTC midnight of its civil date. Minute ticks and the midnight crossing keep
/// the frame; another night or place changes it.
///
/// A key must never throw: if the place's time zone cannot be resolved (for
/// example before the time-zone database loads), the UTC frame is used, and
/// the calculation itself reports the failure.
DateTime observingFrameDate(AstrContext observer) {
  DateTime local;
  try {
    local = observer.localTime;
  } on Object {
    local = observer.selectedDate.toUtc();
  }
  return observingFrameOf(local);
}

/// The night's hours on the forecast's own hour marks: Open-Meteo returns
/// local hours, which fall at :30 or :45 UTC in zones such as India or Nepal.
/// Without forecast hours, [phaseMinutes] places them (the place's local
/// hour marks, for facts that do not wait for weather).
List<DateTime> nightHours(NightInterval night, WeatherForecast? forecast, {int phaseMinutes = 0}) {
  final DateTime start = night.start.toUtc();
  final DateTime end = night.end.toUtc();
  final int phase = forecast == null || forecast.hours.isEmpty ? phaseMinutes : forecast.hours.first.time.toUtc().minute;
  DateTime firstHour = DateTime.utc(start.year, start.month, start.day, start.hour, phase);
  if (firstHour.isAfter(start)) firstHour = firstHour.subtract(const Duration(hours: 1));
  return <DateTime>[
    for (DateTime h = firstHour; h.isBefore(end); h = h.add(const Duration(hours: 1))) h,
  ];
}

/// The key of the observing night of `frameDate` on [site], for [model]: the
/// place, its IANA zone, the effective WGS84 height and its source, and the
/// frame. Every site-dependent night fact keys on exactly these inputs, so a
/// new place, zone, height or night is a new key and a minute tick is not.
/// This is the identity of an observing night (D-21): a place plus a frame
/// date, never "the selected frame".
ObserverInputKey nightKeyFor(AstronomyObserverSite site, DateTime frameDate, {required String model}) =>
    ObserverInputKey.fromAstronomySite(site,
        model: model,
        effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
        instant: frameDate,
        identity: site.timeZoneId);

/// The key of the observer's selected night: [nightKeyFor] at the selected
/// frame, for [model].
ObserverInputKey siteNightKey(AstrContext observer, AstronomyObserverSite site, {required String model}) =>
    nightKeyFor(site, observingFrameDate(observer), model: model);

/// The frame date of the observer's selected night, or null before the observer
/// resolves. A minute tick keeps the value (it compares by value), so nothing
/// that reads only the selected frame recomputes on a tick.
final Provider<DateTime?> selectedNightFrameProvider = Provider<DateTime?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  return observer == null ? null : observingFrameDate(observer);
});

/// The identity of the night of a frame date on the shared site. A minute tick
/// is not a new key; another night, place, zone or height is, and is pending in
/// the same frame.
final ProviderFamily<ObserverInputKey?, DateTime> nightPlotInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  return nightKeyFor(site, frameDate, model: 'night-plot-v1');
});

/// The night's identity for the observer's selected frame: the member of
/// [nightPlotInputKeyFamily] that Home reads.
final Provider<ObserverInputKey?> nightPlotInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  return frame == null ? null : ref.watch(nightPlotInputKeyFamily(frame));
});

/// How available a typed outcome is: computed, outside the supported dates,
/// or not available (a height requirement or a failure).
Availability availabilityOf<T>(AstronomyOutcome<T> outcome) => switch (outcome) {
      AstronomyComputed<T>() => Availability.available,
      AstronomyDateUnsupported<T>() => Availability.missingCoverage,
      _ => Availability.unavailable,
    };

/// The typed failure for an outcome that was not computed, so a caller that
/// reports a [Failure] keeps the reason: an unsupported date, a verified
/// height requirement, or a failure and whether a new attempt can help. Null
/// for a computed outcome.
Failure? astronomyFailureOf<T>(AstronomyOutcome<T> outcome, {String message = 'Calculation unavailable'}) =>
    switch (outcome) {
      AstronomyComputed<T>() => null,
      AstronomyDateUnsupported<T>(:final AstronomyCoverageLimit limit) => AstroDateUnsupportedFailure(limit),
      AstronomyVerifiedHeightRequired<T>() => const AstroVerifiedHeightRequiredFailure(),
      AstronomyFailure<T>(:final AstronomyFailureKind kind, :final bool recoverable, :final Object? cause) =>
        AstroCalculationFailure(message, kind, recoverable: recoverable, cause: cause),
    };

/// The withholding limit for an astronomy [failure] that dependent guidance
/// needed: an unsupported date and a height requirement cannot be retried; a
/// failure can only when a new attempt can help (D-03).
InputLimit astronomyLimitOf(Object? failure, {GuidanceInput input = GuidanceInput.astronomy}) => switch (failure) {
      AstroDateUnsupportedFailure() => InputLimit(input, InputLimitation.unsupported, retryable: false),
      AstroVerifiedHeightRequiredFailure() => InputLimit(input, InputLimitation.heightRequired, retryable: false),
      AstroCalculationFailure(:final bool recoverable) =>
        InputLimit(input, InputLimitation.calculationFailed, retryable: recoverable),
      _ => InputLimit(input, InputLimitation.calculationFailed, retryable: false),
    };

/// The observing night of `frameDate` (D-03, D-10, D-13, D-21): the typed night on the shared
/// site, from the qualified observing boundary. A night that does not occur
/// (polar day), a date outside the supported range, a verified-height
/// requirement and a failure each keep their own outcome, so each consumer
/// can withhold exactly what depends on it. An exception that escapes the
/// boundary is a calculation failure without Retry.
///
/// The night is the noon-to-noon frame the key names (CR-01), the same frame
/// the top bar labels and Objects and Forecast plot, so the computed night is
/// a pure function of the key: before local noon it is the night that began
/// the previous evening, also after its sunrise, whenever the provider first
/// ran.
final FutureProviderFamily<CurrentInput<AstronomyOutcome<ObservingNight>>, DateTime> nightPlotResultFamily =
    FutureProvider.family<CurrentInput<AstronomyOutcome<ObservingNight>>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || site == null) {
    return const CurrentInput<AstronomyOutcome<ObservingNight>>.pending(null);
  }
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  AstronomyOutcome<ObservingNight> night;
  try {
    night = await ephemeris.observingNightForSite(civilDate: frameDate, site: site);
  } on Object catch (error) {
    night = AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
  }
  return CurrentInput<AstronomyOutcome<ObservingNight>>.ready(key, night, availability: availabilityOf(night));
});

/// Home's observing night: the member of [nightPlotResultFamily] for the
/// observer's selected frame, so Home and every other night's reader share one
/// code path. Pending while there is no observer.
final FutureProvider<CurrentInput<AstronomyOutcome<ObservingNight>>> nightPlotResultProvider =
    FutureProvider<CurrentInput<AstronomyOutcome<ObservingNight>>>((Ref ref) async {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  if (frame == null) return const CurrentInput<AstronomyOutcome<ObservingNight>>.pending(null);
  return ref.watch(nightPlotResultFamily(frame).future);
});

/// The settled night for the current key; a late reply for a superseded key
/// is never shown under the new one.
final Provider<CurrentInput<AstronomyOutcome<ObservingNight>>> nightPlotStateProvider =
    Provider<CurrentInput<AstronomyOutcome<ObservingNight>>>(
        (Ref ref) => settledForKey(ref.watch(nightPlotResultProvider), ref.watch(nightPlotInputKeyProvider)));

/// The night interval of a settled night outcome, or null for no night, a
/// pending night or a night that was not calculated.
NightInterval? nightPlotInterval(CurrentInput<AstronomyOutcome<ObservingNight>> night) => switch (night.value) {
      AstronomyComputed<ObservingNight>(:final NightInterval value) => value,
      _ => null,
    };

/// The trajectory's altitudes at each of [instants], read from its own
/// samples. Null when an instant has no sample or a sample is not finite: a
/// curve is never clamped to its last point, padded or estimated.
List<double>? altitudesAt(AstronomyTrajectory curve, List<DateTime> instants) {
  final Map<int, double> byTime = <int, double>{
    for (final AstronomyAltitudeSample s in curve.samples) s.utc.toUtc().millisecondsSinceEpoch: s.altitudeDegrees,
  };
  final List<double> altitudes = <double>[];
  for (final DateTime t in instants) {
    final double? value = byTime[t.toUtc().millisecondsSinceEpoch];
    if (value == null || !value.isFinite) return null;
    altitudes.add(value);
  }
  return altitudes;
}

/// Why the shared observer has no night: the qualified night's typed
/// [failure] (an unsupported date, a verified-height requirement or a failure).
class ObservingNightUnavailable implements Exception {
  const ObservingNightUnavailable(this.failure);

  final Failure failure;

  @override
  String toString() => failure.message;
}

/// The shared observer's night as a plain [ObservingNight], for the observer
/// selection. It is the same qualified night as [nightPlotResultProvider]:
/// only a computed night is a night. Anything else is thrown as
/// [ObservingNightUnavailable] with its typed reason, so the selection never
/// carries a night that the qualified boundary did not establish, and it
/// waits for a resolved selection rather than inventing a window around the
/// device clock.
final FutureProvider<ObservingNight> nightWindowProvider = FutureProvider<ObservingNight>((Ref ref) async {
  await ref.watch(astrContextProvider.future);
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  return switch (night.value) {
    AstronomyComputed<ObservingNight>(:final ObservingNight value) => value,
    null => throw const ObservingNightUnavailable(CalculationFailure('Night unavailable')),
    final AstronomyOutcome<ObservingNight> other =>
      throw ObservingNightUnavailable(astronomyFailureOf(other, message: 'Night unavailable')!),
  };
});
