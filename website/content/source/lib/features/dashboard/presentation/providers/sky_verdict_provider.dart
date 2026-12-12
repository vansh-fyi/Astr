import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/providers/observer_selection_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_selection.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/air_quality_forecast.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/logic/sky_verdict.dart';
import '../../domain/logic/solar_flux_input.dart';
import 'air_quality_provider.dart';
import 'home_facts_provider.dart';
import 'night_window_provider.dart';
import 'space_weather_provider.dart' show solarFluxInputProvider;
import 'visibility_provider.dart';
import 'weather_provider.dart';

export 'night_window_provider.dart' show nightHours, observingFrameDate;

/// Identity of the night's guidance: the shared site night (the place, its
/// IANA zone, the effective WGS84 height and its source, and the observing
/// frame). The display name, generation and minute are excluded: none changes
/// the answer. A new height or height source is a new key, so a verdict
/// computed for another height never shows under this one (D-08).
final Provider<ObserverInputKey?> skyVerdictInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  return siteNightKey(observer, site, model: 'sky-verdict-6');
});

/// The night's sky verdict for the shared observer (docs/next-steps.md B1),
/// tagged with the key captured before any await.
///
/// The sky model runs only when every required input is usable for this
/// place and night: the shared qualified night ([nightPlotResultProvider]),
/// the zone ([VisibilityState.guidanceFor]), the weather for every night hour
/// ([WeatherGuidanceEligibility]), the Moon's geocentric phase
/// ([moonPhaseResultProvider]) and the Sun's and Moon's whole-interval curves
/// on the same site, read at each hour's own sample. Otherwise the result
/// carries one [InputLimit] per withholding input and no verdict, so nothing
/// is computed from absence: no Zone 1, clear sky, moonless night, new Moon
/// or clipped night (D-03, D-10, D-13). Pending is a finite result while this
/// place's zone settles; it never waits on weather, so independent astronomy
/// elsewhere is not held up.
///
/// The verdict does not wait on air quality and never fails on it (D-05): the
/// aerosol optical depth of each night hour is read from
/// [airQualityForecastProvider] as an AsyncValue. While that is pending,
/// failed, unsupported or missing an hour, the hour is computed on
/// `AstrSkyModel.aodReference` and counted in [SkyVerdict.aerosolDefaultedHours],
/// which makes the verdict [Availability.partial]; when air quality arrives the
/// verdict recomputes under the same key, quietly. No air-quality index is read.
final FutureProvider<CurrentInput<SkyVerdict>> skyVerdictResultProvider =
    FutureProvider<CurrentInput<SkyVerdict>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) return CurrentInput<SkyVerdict>.pending(key);
  CurrentInput<SkyVerdict> withheld(Object? error, InputLimit limit, {Availability? availability}) =>
      CurrentInput<SkyVerdict>.failed(key, error,
          availability: availability ??
              (limit.limitation == InputLimitation.unsupported ? Availability.missingCoverage : Availability.unavailable),
          limits: <InputLimit>[limit]);

  // The night first: it fixes the hours every other input is checked for.
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  if (night.key != nightKey) return CurrentInput<SkyVerdict>.pending(key);
  final NightInterval observingNight;
  switch (night.value) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval interval):
      observingNight = interval;
    case AstronomyComputed<ObservingNight>():
      // Polar day: a computed answer with no night, so no verdict, and
      // nothing else to wait for.
      return CurrentInput<SkyVerdict>.ready(
        key,
        const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0),
        availability: Availability.available,
      );
    case null:
      return CurrentInput<SkyVerdict>.pending(key);
    case final AstronomyOutcome<ObservingNight> other:
      final Failure failure = astronomyFailureOf(other, message: 'Night unavailable')!;
      return withheld(failure, astronomyLimitOf(failure), availability: availabilityOf(other));
  }

  final ObserverSelection selection = await ref.watch(observerSelectionProvider.future);
  if (selection.location.latitude != key.latitude || selection.location.longitude != key.longitude) {
    return CurrentInput<SkyVerdict>.pending(key);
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

  // Air quality is read as it stands and never awaited (D-05): pending, failed or unsupported is
  // just no forecast, and every hour then takes the default optical depth and is disclosed as such.
  // The watch recomputes the verdict under the same key when the forecast arrives. Only the optical
  // depth is read, never the health index (D-07).
  final AsyncValue<DataEnvelope<AirQualityForecast>> aq = ref.watch(airQualityForecastProvider);
  final AirQualityForecast? airQuality = usableAirQuality(aq, selection.location);

  // The solar flux is read as it stands and never awaited either (D-22): pending or failed is the
  // reference flux, and a landed value recomputes this verdict under the same key.
  final SolarFluxInput solarFlux = ref.watch(solarFluxInputProvider).valueOrNull ?? SolarFluxInput.reference;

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

  // The Moon's phase is geocentric: its own key (the selected UTC hour) and
  // its own reason. A failed phase is never a new Moon.
  final CurrentInput<MoonPhaseInfo> phase = await ref.watch(moonPhaseResultProvider.future);
  if (phase.key != ref.read(moonPhaseInputKeyProvider)) return CurrentInput<SkyVerdict>.pending(key);
  final MoonPhaseInfo? illumination = phase.value;
  if (illumination == null) {
    return withheld(phase.error, astronomyLimitOf(phase.error, input: GuidanceInput.moonPhase),
        availability: phase.availability);
  }

  // The Sun's and Moon's altitudes at each hour's middle, from one
  // whole-interval curve per body on the same site. A curve that is not
  // computed, or lacks an hour's sample, withholds the verdict: it is never
  // clamped to its last point or read as a Moon below the horizon.
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  final List<DateTime> mids = <DateTime>[for (final DateTime h in hours) h.add(const Duration(minutes: 30))];
  if (mids.isEmpty) {
    return withheld(const CalculationFailure('Night unavailable'), astronomyLimitOf(null));
  }
  final List<List<double>> altitudes = <List<double>>[];
  for (final CelestialBody body in <CelestialBody>[CelestialBody.sun, CelestialBody.moon]) {
    AstronomyOutcome<AstronomyTrajectory> curve;
    try {
      curve = await ephemeris.altitudeTrajectory(body: body, start: mids.first, end: mids.last, site: site);
    } on Object catch (error) {
      curve = AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
    }
    if (curve is! AstronomyComputed<AstronomyTrajectory>) {
      final Failure failure = astronomyFailureOf(curve, message: 'Night unavailable')!;
      return withheld(failure, astronomyLimitOf(failure), availability: availabilityOf(curve));
    }
    final List<double>? hourly = altitudesAt(curve.value, mids);
    if (hourly == null) {
      return withheld(const CalculationFailure('Night unavailable'), astronomyLimitOf(null));
    }
    altitudes.add(hourly);
  }

  final WeatherForecast forecast = weather.payload!;
  final Map<int, HourlyForecast> byHour = <int, HourlyForecast>{
    for (final HourlyForecast h in forecast.hours) h.time.toUtc().millisecondsSinceEpoch: h,
  };
  final double? elevation = selection.elevation?.payload?.metres;
  final (SkyVerdict? verdict, SkyVerdictGap? gap) = SkyVerdictCalculator.compute(
    hours: <SkyHourInput>[
      for (int i = 0; i < hours.length; i++)
        SkyHourInput(
          time: hours[i],
          sunAltitude: altitudes[0][i],
          moonAltitude: altitudes[1][i],
          cloudPercent: byHour[hours[i].millisecondsSinceEpoch]?.cloudCover,
          // The stored hour containing this one, never a neighbour; null when it holds no value.
          aod550: AirQualityEligibility.aod550At(airQuality, hours[i]),
        ),
    ],
    rArt: zone.lightPollution.artificialRatio,
    moonIllumination: illumination.illumination,
    elevationM: elevation,
    latitude: selection.location.latitude,
    longitude: selection.location.longitude,
    solarFlux: solarFlux,
    // The injected observer clock, like the eligibility decision above: the
    // right-now state is the sky at the observer's own instant.
    now: ref.read(observerClockProvider)().toUtc(),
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
  // Stale weather or zone wins; otherwise an unknown height or any dark hour computed on the default
  // optical depth makes the verdict partial, never unavailable.
  final bool stale = weather.availability == Availability.stale || zone.availability == Availability.stale;
  final bool partial = elevation == null || verdict.aerosolDefaultedHours > 0;
  return CurrentInput<SkyVerdict>.ready(
    key,
    verdict,
    availability: stale ? Availability.stale : partial ? Availability.partial : Availability.available,
    reason: weatherGuidance.reason ?? zone.reason,
  );
});

/// The verdict for the current key. A same-key reload (minute tick, routine
/// refresh) keeps the usable value quietly; a new place, night or height is
/// pending in the same frame, so the previous selection's verdict never shows
/// under it.
final Provider<CurrentInput<SkyVerdict>> skyVerdictStateProvider = Provider<CurrentInput<SkyVerdict>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
  final AsyncValue<CurrentInput<SkyVerdict>> result = ref.watch(skyVerdictResultProvider);
  return settledForKey(result, key);
});

/// Whether the provider grid cell [grid] is the one that serves the point ([latitude], [longitude]).
/// The air-quality grid is about 0.4 degrees, so a point within half a degree of the returned cell
/// centre belongs to it; another place is farther away or has another cell.
bool _sameCell(AirQualityGrid grid, double latitude, double longitude) =>
    (grid.latitude - latitude).abs() <= 0.5 && (grid.longitude - longitude).abs() <= 0.5;

/// The air-quality forecast the verdict may use. While a new place's forecast loads, Riverpod still
/// hands back the previous place's value; it is used only when its grid cell is the selected place's
/// (a routine refresh of the same place), so a place switch never computes from, or hides the
/// disclosure behind, another place's hours. A settled value is the cache's answer for this place.
@visibleForTesting
AirQualityForecast? usableAirQuality(AsyncValue<DataEnvelope<AirQualityForecast>> aq, GeoLocation location) {
  final AirQualityForecast? held = aq.valueOrNull?.payload;
  if (held == null) return null;
  return !aq.isLoading || _sameCell(held.grid, location.latitude, location.longitude) ? held : null;
}
