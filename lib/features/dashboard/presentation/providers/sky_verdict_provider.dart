import 'dart:async';
import 'dart:collection';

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
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_selection.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/domain/entities/observing_night_date.dart';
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

/// The verdict's model string (part of its key). The sample projection reproduces this model and
/// records the string, so a catalogue sample set is never joined to a verdict of another model.
const String skyVerdictModel = 'sky-verdict-6';

/// The sample projection's own model string (part of its key).
const String skySamplesModel = 'sky-samples-1';

/// The night state's own model string (part of its key): the verdict model with the cloud-free choice.
const String skyNightStateModel = 'sky-night-state-1';

/// Identity of the guidance for the night of a frame date (D-21): the shared
/// site night (the place, its IANA zone, the effective WGS84 height and its
/// source, and the frame). The display name, generation and minute are
/// excluded: none changes the answer. A new height or height source is a new
/// key, so a verdict computed for another height never shows under this one
/// (D-08).
final ProviderFamily<ObserverInputKey?, DateTime> skyVerdictInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  return nightKeyFor(site, frameDate, model: skyVerdictModel);
});

/// The verdict's identity for the observer's selected frame: the member of
/// [skyVerdictInputKeyFamily] that Home reads.
final Provider<ObserverInputKey?> skyVerdictInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  return frame == null ? null : ref.watch(skyVerdictInputKeyFamily(frame));
});

/// The sky verdict of the night of `frameDate` on the shared site (docs/next-steps.md B1, D-21),
/// tagged with the key captured before any await. Home reads the member for the observer's selected
/// frame ([skyVerdictResultProvider]); Forecast day rows and Upcoming events read the other nights'
/// members, so every night's state and cause come from this one path.
///
/// The sky model runs only when every required input is usable for this
/// place and night: the shared qualified night ([nightPlotResultFamily]),
/// the zone ([VisibilityState.guidanceFor]), the weather for every night hour
/// ([WeatherGuidanceEligibility]), the Moon's geocentric phase
/// ([nightMoonPhaseFamily]) and the Sun's and Moon's whole-interval curves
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
final FutureProviderFamily<CurrentInput<SkyVerdict>, DateTime> skyVerdictResultFamily =
    FutureProvider.family<CurrentInput<SkyVerdict>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(skyVerdictInputKeyFamily(frameDate));
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) return CurrentInput<SkyVerdict>.pending(key);

  final _NightInputs inputs = await _gatherNightInputs(ref,
      frameDate: frameDate, nightKey: nightKey, site: site, weatherRequired: true);
  final _Stop? stop = inputs.stop;
  if (stop != null) return stop.asInput<SkyVerdict>(key);
  if (inputs.polarDay) {
    // Polar day: a computed answer with no night, so no verdict, and nothing else to wait for.
    return CurrentInput<SkyVerdict>.ready(
      key,
      const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0),
      availability: Availability.available,
    );
  }

  return _verdictFromInputs(ref, key, inputs, cloudFree: false);
});

/// Home's sky verdict: the member of [skyVerdictResultFamily] for the observer's selected frame.
final FutureProvider<CurrentInput<SkyVerdict>> skyVerdictResultProvider =
    FutureProvider<CurrentInput<SkyVerdict>>((Ref ref) async {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  if (frame == null) return const CurrentInput<SkyVerdict>.pending(null);
  return ref.watch(skyVerdictResultFamily(frame).future);
});

/// Identity of the keyed sky samples of the night of a frame date: the verdict's site night under the
/// projection's own model string, so both are for the same place, zone, effective height and source,
/// and observing frame.
final ProviderFamily<ObserverInputKey?, DateTime> skySamplesInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  return nightKeyFor(site, frameDate, model: skySamplesModel);
});

/// The samples' identity for the observer's selected frame: the member of [skySamplesInputKeyFamily]
/// that Home and the catalogue read.
final Provider<ObserverInputKey?> skySamplesInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  return frame == null ? null : ref.watch(skySamplesInputKeyFamily(frame));
});

/// The hourly sky samples of the night of `frameDate` for the catalogue's visibility (D-15, D-21): the same inputs
/// [skyVerdictResultFamily] reads (the shared qualified night, the zone, the Moon's phase, the Sun's
/// and Moon's whole-interval altitudes, the air quality and the solar flux), projected hour by hour
/// through [SkyVerdictCalculator.samples] with a forecast value and a clear-sky baseline that differ in
/// the cloud alone.
///
/// Cloud is the one input that does not withhold. The verdict needs a cloud value for every hour; a
/// catalogue row can still say something from the baseline, so an hour with no usable forecast (outside
/// the retained weather window, not covered, invalid, or no forecast at all) keeps its baseline and
/// carries its [SkyCloudOmission]; the cloud is never assumed clear and never inferred from a category.
/// A forecast hour is read at its own instant and carries the time it was last updated, so a row can
/// say how old the cloud it used is. The zone, the night, the Moon and the Sun's and Moon's curves
/// withhold exactly as they do for the verdict, with the same limit per input.
final FutureProviderFamily<CurrentInput<SkySampleSet>, DateTime> skySamplesResultFamily =
    FutureProvider.family<CurrentInput<SkySampleSet>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(skySamplesInputKeyFamily(frameDate));
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) return CurrentInput<SkySampleSet>.pending(key);

  final _NightInputs inputs = await _gatherNightInputs(ref,
      frameDate: frameDate, nightKey: nightKey, site: site, weatherRequired: false);
  final _Stop? stop = inputs.stop;
  if (stop != null) return stop.asInput<SkySampleSet>(key);
  if (inputs.polarDay) {
    // No night, so nothing to sample; the interval is the night's frame.
    final ObservingNight none = inputs.noNight!;
    return CurrentInput<SkySampleSet>.ready(
      key,
      SkySampleSet(
        model: skySamplesModel,
        verdictModel: skyVerdictModel,
        latitude: key.latitude,
        longitude: key.longitude,
        elevationM: null,
        nightStart: none.frameStart.toUtc(),
        nightEnd: none.frameEnd.toUtc(),
        zoneRatio: null,
        moonIllumination: null,
        naturalMean: 1,
        naturalProvenance: SolarFluxProvenance.reference,
        samples: const <SkySample>[],
        aerosolDefaultedHours: 0,
      ),
      availability: Availability.available,
    );
  }

  final ObserverSelection selection = inputs.selection!;
  final VisibilityState zone = inputs.zone!;
  final DataEnvelope<WeatherForecast> weather = inputs.weather!;
  final NightInterval night = inputs.night!;
  final List<DateTime> hours = inputs.hours;
  final double? elevation = inputs.elevation;
  final DateTime now = ref.read(observerClockProvider)();
  final (DateTime, DateTime) supported = ref.read(weatherSupportedWindowProvider)(selection.location);

  // Each hour is judged on its own instant: a forecast that covers part of the night gives those hours
  // a cloud and omits the rest with the reason that hour had.
  final List<SkyHourInput> inputsByHour = <SkyHourInput>[];
  for (int i = 0; i < hours.length; i++) {
    final WeatherGuidanceEligibility hourGuidance = WeatherGuidanceEligibility.evaluate(
      envelope: weather,
      instants: <DateTime>[hours[i]],
      now: now,
      supported: supported,
    );
    final HourlyForecast? covered = hourGuidance.usable ? WeatherGuidanceEligibility.hourAt(weather.payload, hours[i]) : null;
    inputsByHour.add(SkyHourInput(
      time: hours[i],
      sunAltitude: inputs.sunAltitudes[i],
      moonAltitude: inputs.moonAltitudes[i],
      cloudPercent: covered?.cloudCover,
      cloudUpdatedAt: covered?.lastUpdated,
      cloudOmission: covered != null ? null : _omissionOf(hourGuidance.reasons.first),
      aod550: AirQualityEligibility.aod550At(inputs.airQuality, hours[i]),
    ));
  }
  final (SkySampleSet? set, SkySampleGap? gap) = SkyVerdictCalculator.samples(
    hours: inputsByHour,
    rArt: zone.lightPollution.artificialRatio,
    moonIllumination: inputs.illumination!,
    elevationM: elevation,
    nightStart: night.start,
    nightEnd: night.end,
    model: skySamplesModel,
    verdictModel: skyVerdictModel,
    latitude: selection.location.latitude,
    longitude: selection.location.longitude,
    solarFlux: inputs.solarFlux,
  );
  if (set == null) {
    return CurrentInput<SkySampleSet>.failed(key, null, availability: Availability.unavailable, limits: <InputLimit>[
      if (gap == SkySampleGap.zone)
        const InputLimit(GuidanceInput.lightPollution, InputLimitation.invalidValues, retryable: true)
      else
        const InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: false),
    ]);
  }

  // Internal provenance only, as for the verdict. A missing cloud, an unknown height or a defaulted
  // aerosol hour makes the set partial; stale weather or zone wins.
  final bool stale = weather.availability == Availability.stale || zone.availability == Availability.stale;
  final bool partial = elevation == null || set.aerosolDefaultedHours > 0 || !set.cloudComplete;
  return CurrentInput<SkySampleSet>.ready(
    key,
    set,
    availability: stale ? Availability.stale : partial ? Availability.partial : Availability.available,
    reason: inputs.weatherGuidance?.reason ?? zone.reason,
  );
});

/// The selected night's samples: the member of [skySamplesResultFamily] for the observer's selected frame.
final FutureProvider<CurrentInput<SkySampleSet>> skySamplesResultProvider =
    FutureProvider<CurrentInput<SkySampleSet>>((Ref ref) async {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  if (frame == null) return const CurrentInput<SkySampleSet>.pending(null);
  return ref.watch(skySamplesResultFamily(frame).future);
});

/// The settled verdict for the night of `frameDate` (D-05, D-21): a same-key reload keeps the usable
/// value quietly; a new place or height is pending in the same frame under the new key, so another
/// place's verdict never shows under this one.
final ProviderFamily<CurrentInput<SkyVerdict>, DateTime> skyVerdictStateFamily =
    Provider.family<CurrentInput<SkyVerdict>, DateTime>((Ref ref, DateTime frameDate) =>
        settledForKey(ref.watch(skyVerdictResultFamily(frameDate)), ref.watch(skyVerdictInputKeyFamily(frameDate))));

/// The settled sky samples for the night of `frameDate`, under the same guarantee as
/// [skyVerdictStateFamily].
final ProviderFamily<CurrentInput<SkySampleSet>, DateTime> skySamplesStateFamily =
    Provider.family<CurrentInput<SkySampleSet>, DateTime>((Ref ref, DateTime frameDate) =>
        settledForKey(ref.watch(skySamplesResultFamily(frameDate)), ref.watch(skySamplesInputKeyFamily(frameDate))));

/// The first night after today (counting nights from the place's civil date) that is not rated from
/// its weather: a night this many nights after today or earlier is rated like Home when its weather is
/// usable. The owner answered OQ-3 as "rate every covered night" (19-OWNER-DECISIONS.md), so this is
/// the whole selectable range, [kObservingNightRangeDays] (10), the last night the retained weather
/// window holds whole; a covered night at plus 8 to plus 10 is rated, and no forecast skill by lead
/// time is claimed (that claim is unverified, see docs/astr_sky_synthesis.md). To rate fewer nights,
/// change this one number and nothing else; [isNightRated] is the only reader.
const int kRatedNightHorizon = kObservingNightRangeDays;

/// Whether the night of [frameDate] is inside the rating horizon from [placeToday]: not more than
/// [kRatedNightHorizon] nights after today. [placeToday] is the civil date of the observing place, the
/// day [observingNightBounds] counts the selectable nights from, so a night the calendar offers is never
/// beyond the horizon. Nights before today are never beyond the horizon.
bool isNightRated({required DateTime frameDate, required DateTime placeToday}) =>
    DateTime.utc(frameDate.year, frameDate.month, frameDate.day)
        .difference(DateTime.utc(placeToday.year, placeToday.month, placeToday.day))
        .inDays <=
    kRatedNightHorizon;

/// The state of one night for a screen that shows many nights (Forecast rows, event ratings), D-04.
///
/// [verdict] is either the verdict Home would show for the night ([cloudFree] false: the night's own
/// weather is in it) or the astronomical state with cloud as zero ([cloudFree] true: the sky model
/// without weather, whose cause can never be cloud). A cloud-free verdict is **never a clear sky**: a
/// screen that shows it must say that weather is not included, with the existing short pill
/// (Weather unavailable) when [weatherUsable] is false, and must not word, colour or rate it as clear
/// (Pitfall 4). The flag is a required field for that reason: there is no way to build the state
/// without saying which of the two it is.
@immutable
class NightSkyState {
  const NightSkyState({
    required this.verdict,
    required this.cloudFree,
    required this.weatherUsable,
    this.weatherLimit,
  })  : assert(cloudFree || weatherUsable, 'a verdict rated from weather needs usable weather'),
        assert(weatherLimit == null || !weatherUsable, 'a weather limit belongs to a night with no usable weather');

  /// The night's verdict; its [SkyVerdict.state] is null on a polar-day night, which has no night.
  final SkyVerdict verdict;

  /// True when [verdict] was computed with cloud as zero: weather is not included in it.
  final bool cloudFree;

  /// Whether the forecast has usable weather for every hour of the night. A covered night beyond
  /// [kRatedNightHorizon] is cloud-free with this true, so a screen can tell it from an uncovered one.
  final bool weatherUsable;

  /// The weather limit to show beside the state when [weatherUsable] is false; otherwise null.
  final InputLimit? weatherLimit;

  /// Whether the night's own weather is part of [verdict] (the opposite of [cloudFree]).
  bool get weatherIncluded => !cloudFree;
}

/// Identity of the state of the night of a frame date: the verdict's site night under its own model
/// string, so a new place, zone, height or night is a new key.
final ProviderFamily<ObserverInputKey?, DateTime> skyNightStateInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  return nightKeyFor(site, frameDate, model: skyNightStateModel);
});

/// The state of the night of `frameDate` (D-04, D-21), tagged with the key captured before any await.
///
/// The night's inputs are gathered once, without requiring weather (the same gathering as the verdict
/// and the samples). When every night hour has usable weather and the night is inside the rating
/// horizon ([isNightRated]) the result is [skyVerdictResultFamily]'s verdict through the very same
/// function, `cloudFree` false. Otherwise it is [SkyVerdictCalculator.computeCloudFree] with
/// `cloudFree` true, carrying the weather limit when the weather is not usable. Polar day, an
/// unsupported date, a zone limit and a failed night keep the outcomes the verdict has: a polar day is
/// a computed answer with no state (verdict state null, `cloudFree` false), the others are the same
/// failed or pending result with the same limits. Nothing is rated from absent cloud.
final FutureProviderFamily<CurrentInput<NightSkyState>, DateTime> skyNightStateFamily =
    FutureProvider.family<CurrentInput<NightSkyState>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(skyNightStateInputKeyFamily(frameDate));
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) return CurrentInput<NightSkyState>.pending(key);

  final _NightInputs inputs = await _gatherNightInputs(ref,
      frameDate: frameDate, nightKey: nightKey, site: site, weatherRequired: false);
  final _Stop? stop = inputs.stop;
  if (stop != null) return stop.asInput<NightSkyState>(key);
  if (inputs.polarDay) {
    return CurrentInput<NightSkyState>.ready(
      key,
      const NightSkyState(
        verdict: SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0),
        cloudFree: false,
        weatherUsable: true,
      ),
      availability: Availability.available,
    );
  }

  final WeatherGuidanceEligibility weatherGuidance = inputs.weatherGuidance!;
  final bool rated = weatherGuidance.usable &&
      isNightRated(frameDate: frameDate, placeToday: _placeToday(ref, inputs.selection!.location));
  final CurrentInput<SkyVerdict> verdict = _verdictFromInputs(ref, key, inputs, cloudFree: !rated);
  final SkyVerdict? value = verdict.value;
  if (value == null) {
    return CurrentInput<NightSkyState>.failed(key, verdict.error,
        availability: verdict.availability, reason: verdict.reason, limits: verdict.limits);
  }
  return CurrentInput<NightSkyState>.ready(
    key,
    NightSkyState(
      verdict: value,
      cloudFree: !rated,
      weatherUsable: weatherGuidance.usable,
      weatherLimit: weatherGuidance.limit,
    ),
    availability: verdict.availability,
    reason: verdict.reason,
  );
});

/// The settled state for the night of `frameDate`, under the same guarantee as
/// [skyVerdictStateFamily]: a same-key reload keeps the value quietly; a new place or night is pending
/// in the same frame.
final ProviderFamily<CurrentInput<NightSkyState>, DateTime> skyNightStateStateFamily =
    Provider.family<CurrentInput<NightSkyState>, DateTime>((Ref ref, DateTime frameDate) =>
        settledForKey(ref.watch(skyNightStateFamily(frameDate)), ref.watch(skyNightStateInputKeyFamily(frameDate))));

/// Today's civil date in the observing place: the year, month and day of the place's current local
/// time, as a UTC midnight. This is the day the selectable bounds count from, whatever the hour: between
/// local midnight and noon it is still the new date, although the frame of that date has not begun. A key
/// must never throw, so an unresolvable zone uses the UTC clock, as [observingFrameDate] does.
DateTime _placeToday(Ref ref, GeoLocation location) {
  final DateTime now = ref.read(observerClockProvider)();
  try {
    final DateTime local = observerTime(location, now);
    return DateTime.utc(local.year, local.month, local.day);
  } on Object {
    final DateTime utc = now.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }
}

SkyCloudOmission _omissionOf(InputLimitation limitation) => switch (limitation) {
      InputLimitation.unsupported => SkyCloudOmission.unsupported,
      InputLimitation.notCovered => SkyCloudOmission.notCovered,
      InputLimitation.invalidValues => SkyCloudOmission.invalidValues,
      _ => SkyCloudOmission.unavailable,
    };

/// Bounds the per-night calculations (Pitfall 7): at most [maxActive] gatherings reach the Moon and
/// curve calculations at once, in first-in-first-out order, so a week of nights read together cannot
/// flood the main isolate. A job nobody wants any more (its provider was superseded by a new place,
/// date or input) is not started.
final class _NightWorkGate {
  _NightWorkGate({this.maxActive = 2});

  final int maxActive;
  final Queue<Completer<void>> _waiting = Queue<Completer<void>>();
  int _active = 0;

  /// Runs [job] when a place is free, or returns null when [wanted] is false by then.
  Future<T?> run<T>(Future<T> Function() job, {required bool Function() wanted}) async {
    if (_active < maxActive) {
      _active++;
    } else {
      final Completer<void> turn = Completer<void>();
      _waiting.add(turn);
      // The finishing job hands its place over, so the count stays.
      await turn.future;
    }
    try {
      if (!wanted()) return null;
      return await job();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _active--;
      }
    }
  }
}

final Provider<_NightWorkGate> _nightWorkGateProvider = Provider<_NightWorkGate>((Ref ref) => _NightWorkGate());

/// Why the shared night inputs stopped: pending, or one failure with its limits.
class _Stop {
  const _Stop.pending()
      : error = null,
        availability = null,
        reason = null,
        limits = const <InputLimit>[],
        isPending = true;
  const _Stop.failed(this.error, {this.availability, this.reason, this.limits = const <InputLimit>[]}) : isPending = false;

  final bool isPending;
  final Object? error;
  final Availability? availability;
  final FailureReason? reason;
  final List<InputLimit> limits;

  CurrentInput<T> asInput<T>(ObserverInputKey key) => isPending
      ? CurrentInput<T>.pending(key)
      : CurrentInput<T>.failed(key, error, availability: availability, reason: reason, limits: limits);
}

/// The inputs both the verdict and the samples read for one night, gathered once in one order, or the
/// [stop] that withholds them.
class _NightInputs {
  const _NightInputs.stopped(_Stop this.stop)
      : polarDay = false,
        noNight = null,
        night = null,
        selection = null,
        zone = null,
        weather = null,
        weatherGuidance = null,
        airQuality = null,
        solarFlux = SolarFluxInput.reference,
        illumination = null,
        hours = const <DateTime>[],
        sunAltitudes = const <double>[],
        moonAltitudes = const <double>[],
        elevation = null;
  const _NightInputs.polarDay(ObservingNight this.noNight)
      : stop = null,
        polarDay = true,
        night = null,
        selection = null,
        zone = null,
        weather = null,
        weatherGuidance = null,
        airQuality = null,
        solarFlux = SolarFluxInput.reference,
        illumination = null,
        hours = const <DateTime>[],
        sunAltitudes = const <double>[],
        moonAltitudes = const <double>[],
        elevation = null;
  const _NightInputs.ready({
    required NightInterval this.night,
    required ObserverSelection this.selection,
    required VisibilityState this.zone,
    required DataEnvelope<WeatherForecast> this.weather,
    required WeatherGuidanceEligibility this.weatherGuidance,
    required this.airQuality,
    required this.solarFlux,
    required double this.illumination,
    required this.hours,
    required this.sunAltitudes,
    required this.moonAltitudes,
    required this.elevation,
  })  : stop = null,
        polarDay = false,
        noNight = null;

  final _Stop? stop;
  final bool polarDay;
  final ObservingNight? noNight;
  final NightInterval? night;
  final ObserverSelection? selection;
  final VisibilityState? zone;
  final DataEnvelope<WeatherForecast>? weather;
  final WeatherGuidanceEligibility? weatherGuidance;
  final AirQualityForecast? airQuality;
  final SolarFluxInput solarFlux;
  final double? illumination;
  final List<DateTime> hours;
  final List<double> sunAltitudes;
  final List<double> moonAltitudes;
  final double? elevation;
}

/// The verdict of a gathered night, for [skyVerdictResultFamily] (with the night's own cloud) and for
/// [skyNightStateFamily] (with [cloudFree] when weather is not used). One body, so a night with usable
/// weather is exactly the verdict Home shows. [cloudFree] runs [SkyVerdictCalculator.computeCloudFree]
/// instead: the same model with cloud as zero, read from no weather hour, flagged partial because
/// weather is not in it, and aged only by the zone (the weather does not take part).
CurrentInput<SkyVerdict> _verdictFromInputs(
  Ref ref,
  ObserverInputKey key,
  _NightInputs inputs, {
  required bool cloudFree,
}) {
  final ObserverSelection selection = inputs.selection!;
  final DataEnvelope<WeatherForecast> weather = inputs.weather!;
  final WeatherGuidanceEligibility weatherGuidance = inputs.weatherGuidance!;
  final VisibilityState zone = inputs.zone!;
  final List<DateTime> hours = inputs.hours;
  final Map<int, HourlyForecast> byHour = cloudFree
      ? const <int, HourlyForecast>{}
      : <int, HourlyForecast>{
          for (final HourlyForecast h in weather.payload!.hours) h.time.toUtc().millisecondsSinceEpoch: h,
        };
  final double? elevation = inputs.elevation;
  final (SkyVerdict? verdict, SkyVerdictGap? gap) =
      (cloudFree ? SkyVerdictCalculator.computeCloudFree : SkyVerdictCalculator.compute)(
    hours: <SkyHourInput>[
      for (int i = 0; i < hours.length; i++)
        SkyHourInput(
          time: hours[i],
          sunAltitude: inputs.sunAltitudes[i],
          moonAltitude: inputs.moonAltitudes[i],
          cloudPercent: byHour[hours[i].millisecondsSinceEpoch]?.cloudCover,
          // The stored hour containing this one, never a neighbour; null when it holds no value.
          aod550: AirQualityEligibility.aod550At(inputs.airQuality, hours[i]),
        ),
    ],
    rArt: zone.lightPollution.artificialRatio,
    moonIllumination: inputs.illumination!,
    elevationM: elevation,
    latitude: selection.location.latitude,
    longitude: selection.location.longitude,
    solarFlux: inputs.solarFlux,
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
  // optical depth makes the verdict partial, never unavailable. A cloud-free verdict is always partial
  // (the cloud is missing from it, as for the samples) and is never aged by weather it did not use.
  final bool stale = (!cloudFree && weather.availability == Availability.stale) || zone.availability == Availability.stale;
  final bool partial = cloudFree || elevation == null || verdict.aerosolDefaultedHours > 0;
  return CurrentInput<SkyVerdict>.ready(
    key,
    verdict,
    availability: stale ? Availability.stale : partial ? Availability.partial : Availability.available,
    reason: (cloudFree ? null : weatherGuidance.reason) ?? zone.reason,
  );
}

/// The one gathering order of the night's inputs for [skyVerdictResultFamily] and
/// [skySamplesResultFamily], so the two read the same night, zone, weather, air quality, solar flux,
/// Moon phase and curves and cannot disagree about any of them. With [weatherRequired] a weather limit
/// stops the gathering together with a zone limit (the verdict); without it only a zone limit stops it
/// and the weather is left to the caller, hour by hour.
Future<_NightInputs> _gatherNightInputs(
  Ref ref, {
  required DateTime frameDate,
  required ObserverInputKey nightKey,
  required AstronomyObserverSite site,
  required bool weatherRequired,
}) async {
  _NightInputs withheld(Object? error, InputLimit limit, {Availability? availability}) => _NightInputs.stopped(_Stop.failed(error,
      availability: availability ??
          (limit.limitation == InputLimitation.unsupported ? Availability.missingCoverage : Availability.unavailable),
      limits: <InputLimit>[limit]));
  const _NightInputs pending = _NightInputs.stopped(_Stop.pending());
  // Set when this build is replaced (a new place, night or input): nothing after that is published,
  // and work that has not started is not started.
  bool superseded = false;
  ref.onDispose(() => superseded = true);

  // The night first: it fixes the hours every other input is checked for.
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultFamily(frameDate).future);
  if (night.key != nightKey) return pending;
  final NightInterval observingNight;
  switch (night.value) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval interval):
      observingNight = interval;
    case AstronomyComputed<ObservingNight>(value: final ObservingNight none):
      // Polar day: a computed answer with no night, so no verdict, and nothing else to wait for.
      return _NightInputs.polarDay(none);
    case null:
      return pending;
    case final AstronomyOutcome<ObservingNight> other:
      final Failure failure = astronomyFailureOf(other, message: 'Night unavailable')!;
      return withheld(failure, astronomyLimitOf(failure), availability: availabilityOf(other));
  }

  final ObserverSelection selection = await ref.watch(observerSelectionProvider.future);
  if (selection.location.latitude != nightKey.latitude || selection.location.longitude != nightKey.longitude) {
    return pending;
  }

  final VisibilityState zone = ref.watch(visibilityProvider);
  final ZoneGuidance zoneGuidance = zone.guidanceFor(selection.location);
  if (zoneGuidance.pending) return pending;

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
    if (weatherRequired && weatherGuidance.limit != null) weatherGuidance.limit!,
    if (zoneGuidance.limit != null) zoneGuidance.limit!,
  ];
  if (limits.isNotEmpty) {
    final bool unsupported = limits.any((InputLimit l) => l.limitation == InputLimitation.unsupported);
    final bool corrupt = limits.any((InputLimit l) => l.limitation == InputLimitation.corrupt);
    return _NightInputs.stopped(_Stop.failed(
      null,
      availability: unsupported
          ? Availability.missingCoverage
          : corrupt
              ? Availability.corrupt
              : Availability.unavailable,
      reason: (weatherRequired ? weatherGuidance.reason : null) ?? zone.reason,
      limits: limits,
    ));
  }

  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  final _NightWorkGate gate = ref.read(_nightWorkGateProvider);

  // The Moon's phase and the Sun's and Moon's whole-interval curves are this night's own calculations,
  // so they run through the gate. A build that was replaced while it waited, or while it ran, returns
  // pending instead of publishing, and its work is never started if it was replaced in the queue.
  final _NightInputs? gathered = await gate.run<_NightInputs>(() async {
    // The Moon's phase is geocentric: its own key (the selected UTC hour for the selected night, the
    // night's 22:00 anchor for any other) and its own reason. A failed phase is never a new Moon.
    final CurrentInput<MoonPhaseInfo> phase = await ref.watch(nightMoonPhaseFamily(frameDate).future);
    if (superseded || phase.key != ref.read(nightMoonPhaseInputKeyFamily(frameDate))) return pending;
    final MoonPhaseInfo? illumination = phase.value;
    if (illumination == null) {
      return withheld(phase.error, astronomyLimitOf(phase.error, input: GuidanceInput.moonPhase),
          availability: phase.availability);
    }

    // The Sun's and Moon's altitudes at each hour's middle, from one
    // whole-interval curve per body on the same site. A curve that is not
    // computed, or lacks an hour's sample, withholds the result: it is never
    // clamped to its last point or read as a Moon below the horizon.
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

    return _NightInputs.ready(
      night: observingNight,
      selection: selection,
      zone: zone,
      weather: weather,
      weatherGuidance: weatherGuidance,
      airQuality: airQuality,
      solarFlux: solarFlux,
      illumination: illumination.illumination,
      hours: hours,
      sunAltitudes: altitudes[0],
      moonAltitudes: altitudes[1],
      elevation: selection.elevation?.payload?.metres,
    );
  }, wanted: () => !superseded);
  if (gathered == null || superseded) return pending;
  return gathered;
}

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
