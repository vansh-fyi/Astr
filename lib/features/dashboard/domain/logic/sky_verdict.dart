import 'package:flutter/foundation.dart';

import '../../../../core/engine/models/sky_state.dart';
import '../../../../core/utils/astr_sky_model.dart';
import 'solar_flux_input.dart';

/// Inputs for one hour of the observing night, `[time, time + 1 h)`.
@immutable
class SkyHourInput {
  const SkyHourInput({
    required this.time,
    required this.sunAltitude,
    required this.moonAltitude,
    required this.cloudPercent,
    this.aod550,
    this.cloudUpdatedAt,
    this.cloudOmission,
  });

  /// Start of the hour, UTC.
  final DateTime time;

  /// Sun altitude in degrees at the middle of the hour.
  final double sunAltitude;

  /// Moon altitude in degrees at the middle of the hour.
  final double moonAltitude;

  /// Forecast cloud cover in percent; null when the forecast has no value.
  final double? cloudPercent;

  /// Aerosol optical depth at 550 nm for the hour; null when the forecast has no value. A null,
  /// negative or non-finite value is computed with [AstrSkyModel.aodReference] and counted in
  /// [SkyVerdict.aerosolDefaultedHours]. There is deliberately no air-quality-index input: that is a
  /// health scale and never enters the sky model.
  final double? aod550;

  /// When the forecast hour behind [cloudPercent] was last updated, UTC; null when unknown or when
  /// there is no cloud value. Only [SkyVerdictCalculator.samples] reads it: the verdict has no age
  /// limit (no established limit exists), so it never changes a verdict.
  final DateTime? cloudUpdatedAt;

  /// Why [cloudPercent] is absent, when the caller knows. Only [SkyVerdictCalculator.samples] reads
  /// it; a missing value with no stated reason is [SkyCloudOmission.notCovered].
  final SkyCloudOmission? cloudOmission;
}

/// Why a sample hour carries no forecast cloud (D-15): the clear baseline is computed for it and the
/// omission is named, never inferred from a categorical state.
enum SkyCloudOmission {
  /// The forecast has no hour for this instant.
  notCovered,

  /// The instant is outside the weather window the app retains: the 21 observing nights from today minus 10
  /// to today plus 10, from local midnight of day minus 10 to local noon of day plus 11, end excluded.
  unsupported,

  /// The forecast hour holds a value outside its valid range.
  invalidValues,

  /// There is no usable forecast at all (a failed, offline or corrupt fetch).
  unavailable,
}

/// The night's verdict from the sky model (docs/astr_sky_synthesis.md §8–9).
@immutable
class SkyVerdict {
  const SkyVerdict({
    required this.state,
    required this.cause,
    required this.windowStart,
    required this.windowEnd,
    required this.now,
    required this.darkHours,
    required this.moonUpHours,
    this.aerosolDefaultedHours = 0,
    this.firstAerosolDefaulted,
    this.naturalMean = 1,
    this.naturalProvenance = SolarFluxProvenance.reference,
    this.airglowEstimated = false,
  });

  /// The night state; null when there is no astronomical night (the Sun never
  /// reaches -18 degrees), which has no verdict.
  final SkyState? state;

  /// What limits the sky over the window, or over all dark hours without one. That is also the case
  /// when the best window covers less than [AstrSkyModel.windowShareMin] of the dark hours. It can be
  /// `haze` when the aerosol loss reaches [AstrSkyModel.lossNoticeableMag] and exceeds the moon and
  /// light losses (the baseline zone loss still comes from the radiance alone).
  final SkyCause? cause;

  /// The best window, UTC, or null when no run of usable hours is long enough or the best run
  /// covers less than [AstrSkyModel.windowShareMin] of the dark hours (the whole night speaks then).
  final DateTime? windowStart;
  final DateTime? windowEnd;

  /// The "right now" state; null unless [SkyVerdictCalculator.compute]'s `now`
  /// falls in a dark hour.
  final SkyState? now;

  /// Hours with the Sun at or below -18 degrees.
  final int darkHours;

  /// Dark hours with the moon above the horizon.
  final int moonUpHours;

  /// How many of the [darkHours] were computed on the default aerosol optical depth,
  /// [AstrSkyModel.aodReference], because the forecast had no usable value for them (missing, not
  /// finite or negative). The default equals clean air and is not typical, so the verdict is an
  /// optimistic bound for those hours and the screens disclose it. 0 means every dark hour was
  /// measured; equal to [darkHours] means none was. Twilight hours are never counted, and the
  /// provider reports the verdict as partial when this is above 0.
  final int aerosolDefaultedHours;

  /// The start, in UTC, of the earliest dark hour counted in [aerosolDefaultedHours]; null when there is
  /// none. It says only where the default haze begins, so a screen can tell whether a request for new
  /// data could still reach that hour. It never enters the score, the state, the cause or the window.
  final DateTime? firstAerosolDefaulted;

  /// The mean natural term over the dark hours: 1.0 is the 22.0 mag/arcsec² convention and any other
  /// value is the deviation from it that the 30-day solar flux gave (see [AstrSkyModel.naturalTerm]).
  /// 1.0 also when the flux was missing, which is the reference and never zero flux.
  final double naturalMean;

  /// Where the solar flux behind [naturalMean] came from. [SolarFluxProvenance.reference] when the
  /// verdict had no place, no usable flux or no dark hour, since the natural term is then exactly 1 and
  /// the flux played no part. Recorded on every verdict so the fallback is never silent in the data
  /// even when it is silent in the interface.
  final SolarFluxProvenance naturalProvenance;

  /// Whether the interface may say the solar activity was estimated (D-36): the flux did not come from
  /// the live source and `|gamma (F - F_REF)|` is at least [SolarFluxResolver.airglowResolvableMag], so
  /// the fallback can move the result by more than the model resolves ([SolarFluxResolver.airglowDisclosable]).
  /// False for a live flux at any value, for the reference, and whenever the flux changed nothing. The
  /// estimated fallback is otherwise silent in the interface (D-35); only this flag adds words.
  final bool airglowEstimated;

  bool get hasAstronomicalNight => darkHours > 0;
}

/// The forecast cloud of one sample hour, or the named reason it is absent (D-15).
@immutable
class SkyCloud {
  const SkyCloud.forecast(this.percent, {this.updatedAt}) : omission = null;
  const SkyCloud.omitted(SkyCloudOmission this.omission)
      : percent = null,
        updatedAt = null;

  /// Forecast cloud cover in percent, 0 to 100; null when [omission] names why there is none.
  final double? percent;

  /// When the forecast hour was last updated, UTC; null when the source gave no trustworthy time.
  final DateTime? updatedAt;

  /// Why [percent] is null; null when the hour has a forecast value.
  final SkyCloudOmission? omission;

  bool get isForecast => percent != null;

  /// Cloud cover as a fraction, 0 to 1; null when omitted.
  double? get fraction => percent == null ? null : percent!.clamp(0, 100).toDouble() / 100;
}

/// One hour of the observing night, `[time, time + 1 h)`, with the sky model run twice on the same
/// inputs: [clear] is the baseline (no cloud) and [forecast] adds the forecast cloud (D-15). The two
/// share the zone's radiance, the Moon, the aerosol depth, the height and the natural term, so they
/// differ in the cloud alone; the limiting magnitude is the same in both because cloud never enters it.
@immutable
class SkySample {
  const SkySample({
    required this.time,
    required this.sunAltitude,
    required this.moonAltitude,
    required this.aod550,
    required this.aerosolDefaulted,
    required this.cloud,
    required this.clear,
    required this.forecast,
  });

  /// Start of the hour, UTC.
  final DateTime time;

  /// The Sun's and the Moon's altitude in degrees at the middle of the hour, from the qualified
  /// trajectories on the same site. The Sun's decides [dark]; neither is a state or a category.
  final double sunAltitude;
  final double moonAltitude;

  /// The aerosol optical depth the hour was computed with: the forecast value, or
  /// [AstrSkyModel.aodReference] when [aerosolDefaulted].
  final double aod550;

  /// The forecast had no usable aerosol value for this hour, so the clear-air reference stood in.
  final bool aerosolDefaulted;

  /// The forecast cloud, or the reason it is absent.
  final SkyCloud cloud;

  /// The hour with no cloud: the clear-sky baseline.
  final SkyHour clear;

  /// The hour with the forecast cloud; null when [cloud] is omitted. Never filled from a baseline.
  final SkyHour? forecast;

  DateTime get end => time.add(const Duration(hours: 1));

  /// The Sun is at or below -18 degrees at the middle of the hour (the model's definition of dark).
  bool get dark => clear.dark;

  /// The reported naked-eye limiting magnitude, a number from the model and never a category.
  double get limitingMagnitude => clear.nelm;

  /// Effective sky brightness in mag/arcsec2.
  double get skyBrightness => clear.sqm;

  /// Whether [instant] lies in this hour, half-open.
  bool covers(DateTime instant) {
    final DateTime t = instant.toUtc();
    return !t.isBefore(time) && t.isBefore(end);
  }
}

/// Why a [SkySampleSet] could not be built from the inputs given.
enum SkySampleGap { zone, moon, geometry }

/// The selected night as keyed hourly [SkySample]s, with the inputs that make two sets comparable
/// (D-15). The presentation provider builds it from the shared qualified night, the Sun and Moon
/// trajectories, the zone, the weather, the air quality and the solar flux the Home verdict reads, so
/// a catalogue row and Home answer from the same night. Pure data: no clock, no service.
@immutable
class SkySampleSet {
  const SkySampleSet({
    required this.model,
    required this.verdictModel,
    required this.latitude,
    required this.longitude,
    required this.elevationM,
    required this.nightStart,
    required this.nightEnd,
    required this.zoneRatio,
    required this.moonIllumination,
    required this.naturalMean,
    required this.naturalProvenance,
    required this.samples,
    required this.aerosolDefaultedHours,
  });

  /// The projection's own model string (it is part of the provider key).
  final String model;

  /// The verdict model these samples reproduce, for example `sky-verdict-6`: a sample set whose
  /// verdict model differs from Home's is not the same science and is never joined to it.
  final String verdictModel;

  /// The place the samples were computed for, in degrees.
  final double latitude;
  final double longitude;

  /// The height the extinction used, in metres; null when none was known (sea level, partial).
  final double? elevationM;

  /// The selected night, UTC: the interval the samples were built for.
  final DateTime nightStart;
  final DateTime nightEnd;

  /// The zone's raw artificial-to-natural zenith ratio shared by every hour; null for a night that
  /// does not occur (polar day), where nothing is sampled.
  final double? zoneRatio;

  /// The Moon's geocentric illuminated fraction shared by every hour; null when nothing is sampled.
  final double? moonIllumination;

  /// The mean natural term over the dark hours and where the solar flux behind it came from, as on
  /// [SkyVerdict].
  final double naturalMean;
  final SolarFluxProvenance naturalProvenance;

  /// The hours in order, `[time, time + 1 h)`, each used only within its own support.
  final List<SkySample> samples;

  /// Dark hours computed on the default aerosol depth, as [SkyVerdict.aerosolDefaultedHours].
  final int aerosolDefaultedHours;

  /// Hours with no forecast cloud: the clear baseline stands for them and they are labelled omitted.
  int get cloudOmittedHours => samples.where((SkySample s) => !s.cloud.isForecast).length;

  /// Every hour has a forecast cloud, so [forecastHours] is the verdict's input field for field.
  bool get cloudComplete => cloudOmittedHours == 0;

  /// The model hours with the forecast cloud, in order, or null when any hour is omitted. This is the
  /// list [SkyVerdictCalculator.compute] feeds to [AstrSkyModel.nightState].
  List<SkyHour>? get forecastHours => cloudComplete ? <SkyHour>[for (final SkySample s in samples) s.forecast!] : null;

  /// The clear-sky baseline hours, in order.
  List<SkyHour> get clearHours => <SkyHour>[for (final SkySample s in samples) s.clear];

  /// The sample whose hour holds [instant], or null: never a neighbour and never extrapolated.
  SkySample? at(DateTime instant) {
    for (final SkySample s in samples) {
      if (s.covers(instant)) return s;
    }
    return null;
  }
}

/// Why a verdict could not be computed from complete inputs.
enum SkyVerdictGap { weatherHours, zone }

/// Builds the hourly model inputs and runs [AstrSkyModel]. Pure: the provider
/// gathers the inputs, this never invents one.
abstract final class SkyVerdictCalculator {
  /// [rArt] is the release's artificial-to-natural zenith ratio.
  /// [elevationM] null computes extinction at sea level and yields a partial verdict.
  ///
  /// [solarFlux] is the 30-day solar flux input with its provenance (D-22) and [latitude] and
  /// [longitude] the selected place. The natural term is the airglow term alone (zodiacal light and
  /// starlight were dropped under D-21, so it needs no place or time geometry and is one value for the
  /// night): it is applied only for a finite place and a finite positive flux. Without either, or with
  /// no dark hour, it is exactly 1 and the provenance is [SolarFluxProvenance.reference], which gives
  /// the Phase 13 result field for field. The estimated fallback never changes the verdict's
  /// availability; it only sets [SkyVerdict.airglowEstimated] under the D-36 rule.
  ///
  /// Returns the gap instead of a verdict when an hour has no cloud value.
  static (SkyVerdict?, SkyVerdictGap?) compute({
    required List<SkyHourInput> hours,
    required double rArt,
    required double moonIllumination,
    required double? elevationM,
    required DateTime now,
    double? latitude,
    double? longitude,
    SolarFluxInput? solarFlux,
  }) {
    if (!rArt.isFinite || rArt < 0) return (null, SkyVerdictGap.zone);
    if (hours.any((SkyHourInput h) => h.cloudPercent == null || !h.cloudPercent!.isFinite)) {
      return (null, SkyVerdictGap.weatherHours);
    }
    final double phase = AstrSkyModel.phaseAngleFromIllumination(moonIllumination.clamp(0, 1));
    final SolarFluxInput usable = _usableFlux(latitude, longitude, solarFlux);
    final double natural = AstrSkyModel.naturalTerm(usable.f30);

    final List<SkyHour> model = <SkyHour>[
      for (final SkyHourInput h in hours)
        _modelHour(h, cloud: h.cloudPercent!.clamp(0, 100) / 100, rArt: rArt, phaseAngleDeg: phase, elevationM: elevationM, natural: natural),
    ];
    int aerosolDefaulted = 0;
    DateTime? firstDefaulted;
    for (int i = 0; i < hours.length; i++) {
      if (model[i].dark && _aodMissing(hours[i])) {
        aerosolDefaulted++;
        final DateTime start = hours[i].time.toUtc();
        if (firstDefaulted == null || start.isBefore(firstDefaulted)) firstDefaulted = start;
      }
    }

    final NightSky? night = AstrSkyModel.nightState(model);
    // A null window also means the whole-night fallback: the best run was too short a share of the
    // dark hours (AstrSkyModel.windowShareMin), so the cause and the window times follow all of them.
    final SkyWindow? window = night?.window;
    final List<SkyHour> span = window != null
        ? model.sublist(window.start, window.end)
        : model.where((SkyHour h) => h.dark).toList();
    SkyCause? cause;
    if (span.isNotEmpty) {
      double mean(double Function(SkyHour) f) => span.fold<double>(0, (double a, SkyHour h) => a + f(h)) / span.length;
      final double meanArt = mean((SkyHour h) => h.rArt);
      cause = AstrSkyModel.why(
        cloud: mean((SkyHour h) => h.cloud),
        rArt: meanArt,
        rEff: meanArt + mean((SkyHour h) => h.bMoon),
        aerosolLoss: mean((SkyHour h) => h.aerosolLoss),
        rEq: mean((SkyHour h) => h.rEq),
        natural: mean((SkyHour h) => h.natural),
      );
    }

    SkyState? nowState;
    for (int i = 0; i < hours.length; i++) {
      final DateTime start = hours[i].time;
      if (!now.isBefore(start) && now.isBefore(start.add(const Duration(hours: 1)))) {
        nowState = AstrSkyModel.instantState(model[i]);
        break;
      }
    }

    final List<SkyHour> darkSpan = model.where((SkyHour h) => h.dark).toList();
    final double naturalMean =
        darkSpan.isEmpty ? 1 : darkSpan.fold<double>(0, (double a, SkyHour h) => a + h.natural) / darkSpan.length;

    // The flux is attributed only when it was used: a night with no dark hour never touched it.
    final bool used = darkSpan.isNotEmpty;
    final SolarFluxInput applied = used ? usable : SolarFluxInput.reference;

    final (int moonUp, int _) = AstrSkyModel.moonHours(
      <bool>[for (final SkyHour h in model) h.dark],
      <double>[for (final SkyHourInput h in hours) h.moonAltitude],
    );

    return (
      SkyVerdict(
        state: night?.state,
        cause: cause,
        windowStart: window == null ? null : hours[window.start].time,
        windowEnd: window == null ? null : hours[window.end - 1].time.add(const Duration(hours: 1)),
        now: nowState,
        darkHours: model.where((SkyHour h) => h.dark).length,
        moonUpHours: moonUp,
        aerosolDefaultedHours: aerosolDefaulted,
        firstAerosolDefaulted: firstDefaulted,
        naturalMean: naturalMean,
        naturalProvenance: applied.provenance,
        airglowEstimated: SolarFluxResolver.airglowDisclosable(applied),
      ),
      null,
    );
  }

  /// The astronomical state of a night, which is the same sky model run with every hour's cloud as
  /// zero cloud (D-04). It takes the same parameters as [compute] and runs the very same code, so the
  /// model, the aerosol default, the natural term and the zone check are not a second implementation;
  /// the only difference is that each hour's `cloudPercent` (present, absent or invalid) is replaced
  /// by 0 before the model sees it. No cloud value is invented, extrapolated or read from the hours.
  ///
  /// The result is **not a clear sky and says nothing about weather**: it is the sky the zone, the
  /// Moon, the aerosol depth and the natural term leave when cloud is left out. Its [SkyVerdict.cause]
  /// can therefore never be cloud (with no cloud, `AstrSkyModel.why` cannot cap the state), and a
  /// caller must carry the fact that weather was not included beside the verdict, which is what
  /// `NightSkyState.cloudFree` is for. The only gap it can return is [SkyVerdictGap.zone].
  static (SkyVerdict?, SkyVerdictGap?) computeCloudFree({
    required List<SkyHourInput> hours,
    required double rArt,
    required double moonIllumination,
    required double? elevationM,
    required DateTime now,
    double? latitude,
    double? longitude,
    SolarFluxInput? solarFlux,
  }) =>
      compute(
        hours: <SkyHourInput>[
          for (final SkyHourInput h in hours)
            SkyHourInput(
              time: h.time,
              sunAltitude: h.sunAltitude,
              moonAltitude: h.moonAltitude,
              cloudPercent: 0,
              aod550: h.aod550,
            ),
        ],
        rArt: rArt,
        moonIllumination: moonIllumination,
        elevationM: elevationM,
        now: now,
        latitude: latitude,
        longitude: longitude,
        solarFlux: solarFlux,
      );

  /// The keyed hourly samples of one night for the catalogue's visibility (D-15), built by the same
  /// sky model as [compute] from the same [SkyHourInput]s. Each hour is computed twice: with its forecast
  /// cloud, and as a clear-sky baseline that shares the zone radiance [rArt], the Moon, the aerosol depth,
  /// [elevationM] and the natural term. An hour whose cloud is null or not finite is never dropped and
  /// never assumed clear: it keeps its clear baseline, has no forecast hour and carries its
  /// [SkyCloudOmission]. There is no clock input: the samples do not depend on one, so a live reading
  /// reprojects the same set.
  ///
  /// [nightStart] and [nightEnd] are the selected night; every hour must overlap it, be UTC and follow
  /// the previous one without overlap, otherwise the inputs are for another night and the set is refused
  /// ([SkySampleGap.geometry]). An invalid zone ratio is [SkySampleGap.zone] and a non-finite Moon
  /// illumination is [SkySampleGap.moon]; nothing is replaced by a default.
  static (SkySampleSet?, SkySampleGap?) samples({
    required List<SkyHourInput> hours,
    required double rArt,
    required double moonIllumination,
    required double? elevationM,
    required DateTime nightStart,
    required DateTime nightEnd,
    required String model,
    required String verdictModel,
    required double latitude,
    required double longitude,
    SolarFluxInput? solarFlux,
  }) {
    if (!rArt.isFinite || rArt < 0) return (null, SkySampleGap.zone);
    if (!moonIllumination.isFinite) return (null, SkySampleGap.moon);
    final DateTime start = nightStart.toUtc();
    final DateTime end = nightEnd.toUtc();
    if (!latitude.isFinite || !longitude.isFinite || !end.isAfter(start)) return (null, SkySampleGap.geometry);
    DateTime? previousEnd;
    for (final SkyHourInput h in hours) {
      final DateTime hourEnd = h.time.add(const Duration(hours: 1));
      final bool inOrder = previousEnd == null || !h.time.isBefore(previousEnd);
      final bool inNight = h.time.isBefore(end) && hourEnd.isAfter(start);
      if (!h.time.isUtc || !inOrder || !inNight || !h.sunAltitude.isFinite || !h.moonAltitude.isFinite) {
        return (null, SkySampleGap.geometry);
      }
      previousEnd = hourEnd;
    }

    final double phase = AstrSkyModel.phaseAngleFromIllumination(moonIllumination.clamp(0, 1));
    final SolarFluxInput usable = _usableFlux(latitude, longitude, solarFlux);
    final double natural = AstrSkyModel.naturalTerm(usable.f30);

    final List<SkySample> out = <SkySample>[];
    for (final SkyHourInput h in hours) {
      final bool hasCloud = h.cloudPercent != null && h.cloudPercent!.isFinite;
      final SkyCloud cloud = hasCloud
          ? SkyCloud.forecast(h.cloudPercent!.clamp(0, 100).toDouble(), updatedAt: h.cloudUpdatedAt?.toUtc())
          : SkyCloud.omitted(h.cloudOmission ?? SkyCloudOmission.notCovered);
      SkyHour hour(double fraction) =>
          _modelHour(h, cloud: fraction, rArt: rArt, phaseAngleDeg: phase, elevationM: elevationM, natural: natural);
      out.add(SkySample(
        time: h.time,
        sunAltitude: h.sunAltitude,
        moonAltitude: h.moonAltitude,
        aod550: _aodOf(h),
        aerosolDefaulted: _aodMissing(h),
        cloud: cloud,
        clear: hour(0),
        forecast: hasCloud ? hour(cloud.fraction!) : null,
      ));
    }
    final List<SkySample> dark = out.where((SkySample s) => s.dark).toList();
    final double naturalMean =
        dark.isEmpty ? 1 : dark.fold<double>(0, (double a, SkySample s) => a + s.clear.natural) / dark.length;
    final SolarFluxInput applied = dark.isNotEmpty ? usable : SolarFluxInput.reference;
    return (
      SkySampleSet(
        model: model,
        verdictModel: verdictModel,
        latitude: latitude,
        longitude: longitude,
        elevationM: elevationM,
        nightStart: start,
        nightEnd: end,
        zoneRatio: rArt,
        moonIllumination: moonIllumination.clamp(0, 1).toDouble(),
        naturalMean: naturalMean,
        naturalProvenance: applied.provenance,
        samples: List<SkySample>.unmodifiable(out),
        aerosolDefaultedHours: dark.where((SkySample s) => s.aerosolDefaulted).length,
      ),
      null,
    );
  }

  static bool _aodMissing(SkyHourInput h) => h.aod550 == null || !h.aod550!.isFinite || h.aod550! < 0;

  static double _aodOf(SkyHourInput h) => _aodMissing(h) ? AstrSkyModel.aodReference : h.aod550!;

  /// One hour of the sky model for [h] at [cloud] (a fraction, 0 to 1). The verdict and the sample
  /// projection both build their hours here, so a forecast sample is the verdict's hour field for field
  /// and the clear baseline differs from it in the cloud alone (D-15).
  static SkyHour _modelHour(
    SkyHourInput h, {
    required double cloud,
    required double rArt,
    required double phaseAngleDeg,
    required double? elevationM,
    required double natural,
  }) =>
      AstrSkyModel.hourQuality(
        dark: h.sunAltitude <= AstrSkyModel.sunAltitudeDark,
        cloud: cloud,
        rArt: rArt,
        // Looking at the zenith, the separation from the moon is its zenith angle. The extinction
        // is per hour, from that hour's AOD (the reference when missing).
        bMoon: AstrSkyModel.moonRatio(
          obsZenithDeg: 0,
          moonZenithDeg: 90 - h.moonAltitude,
          separationDeg: 90 - h.moonAltitude,
          phaseAngleDeg: phaseAngleDeg,
          kV: AstrSkyModel.extinctionKV(aod550: _aodOf(h), elevationM: elevationM ?? 0),
        ),
        aerosolLoss: AstrSkyModel.aerosolLossMag(_aodOf(h)),
        natural: natural,
      );

  /// The flux the natural term runs on: [flux] for a finite place and a finite positive flux, else the
  /// reference (term exactly 1). A missing place is never guessed.
  static SolarFluxInput _usableFlux(double? latitude, double? longitude, SolarFluxInput? flux) {
    if (flux == null || latitude == null || longitude == null) return SolarFluxInput.reference;
    if (!latitude.isFinite || !longitude.isFinite) return SolarFluxInput.reference;
    if (!flux.f30.isFinite || flux.f30 <= 0) return SolarFluxInput.reference;
    return flux;
  }
}
