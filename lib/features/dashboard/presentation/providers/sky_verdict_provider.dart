import 'dart:async';

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_selection_provider.dart';
import '../../../astronomy/domain/entities/astronomy_state.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astronomy_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/observer_selection.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/logic/sky_verdict.dart';
import 'visibility_provider.dart';
import 'weather_provider.dart';

/// The night's sky verdict for the shared observer (docs/next-steps.md B1):
/// the sky model fed with real hourly inputs. Loading while an input loads;
/// unavailable with the reason when one is missing; stale when an input is
/// stale; partial when the elevation is unknown. Never a default input.
final FutureProvider<DataEnvelope<SkyVerdict>> skyVerdictProvider =
    FutureProvider<DataEnvelope<SkyVerdict>>((Ref ref) async {
  final ObserverSelection selection = await ref.watch(observerSelectionProvider.future);
  final ObservingNight observingNight = selection.night;
  if (observingNight is! NightInterval) {
    // Polar day: no night, so no verdict, and nothing else to wait for.
    return const DataEnvelope<SkyVerdict>(
      availability: Availability.available,
      payload: SkyVerdict(
        state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0),
    );
  }

  final VisibilityState zone = ref.watch(visibilityProvider);
  if (zone.isLoading || zone.availability == null) return Completer<DataEnvelope<SkyVerdict>>().future;
  if (!zone.lightPollution.isAvailable) {
    return DataEnvelope<SkyVerdict>(
      availability: zone.availability == Availability.missingCoverage ? Availability.missingCoverage : Availability.unavailable,
      reason: zone.reason,
      message: 'Light pollution unavailable',
    );
  }

  final DataEnvelope<WeatherForecast> weather = await ref.watch(weatherForecastProvider.future);
  final WeatherForecast? forecast = weather.payload;
  if (forecast == null) {
    return DataEnvelope<SkyVerdict>.failed(weather.reason ?? FailureReason.providerUnavailable,
        message: 'Weather unavailable');
  }

  final AstronomyState astronomy = await ref.watch(astronomyProvider.future);

  // Every hour that overlaps the night, on the forecast's own hour marks:
  // Open-Meteo returns local hours, which fall at :30 or :45 UTC in zones
  // such as India or Nepal. A missing hour stays missing (weatherHours gap).
  final DateTime start = observingNight.start.toUtc();
  final DateTime end = observingNight.end.toUtc();
  final int phaseMinutes = forecast.hours.isEmpty ? 0 : forecast.hours.first.time.toUtc().minute;
  DateTime firstHour = DateTime.utc(start.year, start.month, start.day, start.hour, phaseMinutes);
  if (firstHour.isAfter(start)) firstHour = firstHour.subtract(const Duration(hours: 1));
  final List<DateTime> hours = <DateTime>[
    for (DateTime h = firstHour; h.isBefore(end); h = h.add(const Duration(hours: 1))) h,
  ];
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
    return DataEnvelope<SkyVerdict>.failed(FailureReason.providerUnavailable,
        message: gap == SkyVerdictGap.weatherHours ? 'Weather does not cover tonight' : 'Light pollution unavailable');
  }

  final bool stale = weather.availability == Availability.stale || zone.availability == Availability.stale;
  return DataEnvelope<SkyVerdict>(
    availability: stale ? Availability.stale : elevation == null ? Availability.partial : Availability.available,
    payload: verdict,
    reason: stale ? (weather.reason ?? zone.reason) : null,
    message: elevation == null && !stale ? 'Elevation unknown: extinction computed at sea level' : null,
  );
});
