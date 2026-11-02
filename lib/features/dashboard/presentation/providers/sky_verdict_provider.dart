import 'dart:async';

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/providers/observer_selection_provider.dart';
import '../../../astronomy/domain/entities/astronomy_state.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astronomy_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_selection.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/logic/sky_verdict.dart';
import 'visibility_provider.dart';
import 'weather_provider.dart';

/// The local noon-to-noon frame holding the observer's selected time, as the
/// UTC midnight of its civil date. Minute ticks and the midnight crossing keep
/// the frame; another night or place changes it.
DateTime observingFrameDate(AstrContext observer) {
  final DateTime local = observer.localTime;
  return DateTime.utc(local.year, local.month, local.hour < 12 ? local.day - 1 : local.day);
}

/// Identity of the night's guidance: the place and the observing frame. The
/// display name, generation and minute are excluded: none changes the answer.
final Provider<ObserverInputKey?> skyVerdictInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'sky-verdict-v1', instant: observingFrameDate(observer));
});

/// The night's hours on the forecast's own hour marks: Open-Meteo returns
/// local hours, which fall at :30 or :45 UTC in zones such as India or Nepal.
List<DateTime> nightHours(NightInterval night, WeatherForecast? forecast) {
  final DateTime start = night.start.toUtc();
  final DateTime end = night.end.toUtc();
  final int phaseMinutes = forecast == null || forecast.hours.isEmpty ? 0 : forecast.hours.first.time.toUtc().minute;
  DateTime firstHour = DateTime.utc(start.year, start.month, start.day, start.hour, phaseMinutes);
  if (firstHour.isAfter(start)) firstHour = firstHour.subtract(const Duration(hours: 1));
  return <DateTime>[
    for (DateTime h = firstHour; h.isBefore(end); h = h.add(const Duration(hours: 1))) h,
  ];
}

/// The night's sky verdict for the shared observer (docs/next-steps.md B1),
/// tagged with the key captured before any await.
///
/// The sky model runs only when every required input is usable for this
/// place and night: the zone ([VisibilityState.guidanceFor]) and the weather
/// for every night hour ([WeatherGuidanceEligibility]). Otherwise the result
/// carries one [InputLimit] per withholding input and no verdict, so nothing
/// is computed from absence: no Zone 1, clear sky or moonless night. Pending
/// is a finite result while this place's zone settles; it never waits on
/// weather, so independent astronomy elsewhere is not held up.
final FutureProvider<CurrentInput<SkyVerdict>> skyVerdictResultProvider =
    FutureProvider<CurrentInput<SkyVerdict>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
  if (key == null) return const CurrentInput<SkyVerdict>.pending(null);
  final ObserverSelection selection = await ref.watch(observerSelectionProvider.future);
  final ObservingNight observingNight = selection.night;
  if (observingNight is! NightInterval) {
    // Polar day: no night, so no verdict, and nothing else to wait for.
    return CurrentInput<SkyVerdict>.ready(
      key,
      const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0),
      availability: Availability.available,
    );
  }

  final VisibilityState zone = ref.watch(visibilityProvider);
  final ZoneGuidance zoneGuidance = zone.guidanceFor(selection.location);
  if (zoneGuidance.pending) return CurrentInput<SkyVerdict>.pending(key);

  final DataEnvelope<WeatherForecast> weather = await ref.watch(weatherForecastProvider.future);
  final List<DateTime> hours = nightHours(observingNight, weather.payload);
  final WeatherGuidanceEligibility weatherGuidance = WeatherGuidanceEligibility.evaluate(
    envelope: weather,
    instants: hours,
    now: ref.read(observerClockProvider)(),
    supported: ref.read(weatherSupportedWindowProvider)(selection.location),
  );

  final List<InputLimit> limits = <InputLimit>[
    if (weatherGuidance.limit != null) weatherGuidance.limit!,
    if (zoneGuidance.limit != null) zoneGuidance.limit!,
  ];
  if (limits.isNotEmpty) {
    final bool unsupported = limits.any((InputLimit l) => l.limitation == InputLimitation.unsupported);
    final bool corrupt = limits.any((InputLimit l) => l.limitation == InputLimitation.corrupt);
    return CurrentInput<SkyVerdict>.failed(
      key,
      null,
      availability: unsupported
          ? Availability.missingCoverage
          : corrupt
              ? Availability.corrupt
              : Availability.unavailable,
      reason: weatherGuidance.reason ?? zone.reason,
      limits: limits,
    );
  }

  final WeatherForecast forecast = weather.payload!;
  final AstronomyState astronomy = await ref.watch(astronomyProvider.future);
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  final double lat = selection.location.latitude;
  final double long = selection.location.longitude;
  final Duration span = Duration(hours: hours.length - 1);
  final DateTime firstMid = hours.first.add(const Duration(minutes: 30));
  // Trajectories are sampled every 15 minutes; every fourth point is an hour.
  List<double> hourly(List<GraphPoint> points) =>
      <double>[for (int i = 0; i < hours.length; i++) points[(i * 4).clamp(0, points.length - 1)].value];
  final List<double> sun = hourly(await ephemeris.calculateAltitudeTrajectory(
      body: CelestialBody.sun, startTime: firstMid, lat: lat, long: long, duration: span));
  final List<double> moon = hourly(await ephemeris.calculateAltitudeTrajectory(
      body: CelestialBody.moon, startTime: firstMid, lat: lat, long: long, duration: span));

  final Map<int, HourlyForecast> byHour = <int, HourlyForecast>{
    for (final HourlyForecast h in forecast.hours) h.time.toUtc().millisecondsSinceEpoch: h,
  };
  final double? elevation = selection.elevation?.payload?.metres;
  final (SkyVerdict? verdict, SkyVerdictGap? gap) = SkyVerdictCalculator.compute(
    hours: <SkyHourInput>[
      for (int i = 0; i < hours.length; i++)
        SkyHourInput(
          time: hours[i],
          sunAltitude: sun[i],
          moonAltitude: moon[i],
          cloudPercent: byHour[hours[i].millisecondsSinceEpoch]?.cloudCover,
        ),
    ],
    radiance: zone.lightPollution.brightnessRatio,
    moonIllumination: astronomy.moonPhaseInfo.illumination,
    elevationM: elevation,
    now: DateTime.now().toUtc(),
  );
  if (verdict == null) {
    // The eligibility checks above cover both gaps; this keeps the model honest.
    return CurrentInput<SkyVerdict>.failed(key, null, availability: Availability.unavailable, limits: <InputLimit>[
      if (gap == SkyVerdictGap.weatherHours)
        const InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)
      else
        const InputLimit(GuidanceInput.lightPollution, InputLimitation.invalidValues, retryable: true),
    ]);
  }

  // Internal provenance only: a due refresh is never shown (D-10), and a
  // failed refresh that kept covered hours does not withhold the verdict.
  final bool stale = weather.availability == Availability.stale || zone.availability == Availability.stale;
  return CurrentInput<SkyVerdict>.ready(
    key,
    verdict,
    availability: stale ? Availability.stale : elevation == null ? Availability.partial : Availability.available,
    reason: weatherGuidance.reason ?? zone.reason,
  );
});

/// The verdict as a plain envelope, for consumers not yet reading
/// [skyVerdictStateProvider]. Pending never completes, as before; a withheld
/// verdict keeps its availability and reason.
final FutureProvider<DataEnvelope<SkyVerdict>> skyVerdictProvider =
    FutureProvider<DataEnvelope<SkyVerdict>>((Ref ref) async {
  final CurrentInput<SkyVerdict> result = await ref.watch(skyVerdictResultProvider.future);
  if (result.isLoading) return Completer<DataEnvelope<SkyVerdict>>().future;
  final SkyVerdict? value = result.value;
  if (value == null) {
    return DataEnvelope<SkyVerdict>(
        availability: result.availability ?? Availability.unavailable, reason: result.reason);
  }
  return DataEnvelope<SkyVerdict>(
      availability: result.availability ?? Availability.available, payload: value, reason: result.reason);
});

/// The verdict for the current key. A same-key reload (minute tick, routine
/// refresh) keeps the usable value quietly; a new place or night is pending in
/// the same frame, so the previous selection's verdict never shows under it.
final Provider<CurrentInput<SkyVerdict>> skyVerdictStateProvider = Provider<CurrentInput<SkyVerdict>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
  final AsyncValue<CurrentInput<SkyVerdict>> result = ref.watch(skyVerdictResultProvider);
  return settledForKey(result, key);
});
