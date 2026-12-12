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

    bool aodMissing(SkyHourInput h) => h.aod550 == null || !h.aod550!.isFinite || h.aod550! < 0;
    double aodOf(SkyHourInput h) => aodMissing(h) ? AstrSkyModel.aodReference : h.aod550!;

    final List<SkyHour> model = <SkyHour>[
      for (final SkyHourInput h in hours)
        AstrSkyModel.hourQuality(
          dark: h.sunAltitude <= AstrSkyModel.sunAltitudeDark,
          cloud: h.cloudPercent!.clamp(0, 100) / 100,
          rArt: rArt,
          // Looking at the zenith, the separation from the moon is its zenith angle. The extinction
          // is per hour, from that hour's AOD (the reference when missing).
          bMoon: AstrSkyModel.moonRatio(
            obsZenithDeg: 0,
            moonZenithDeg: 90 - h.moonAltitude,
            separationDeg: 90 - h.moonAltitude,
            phaseAngleDeg: phase,
            kV: AstrSkyModel.extinctionKV(aod550: aodOf(h), elevationM: elevationM ?? 0),
          ),
          aerosolLoss: AstrSkyModel.aerosolLossMag(aodOf(h)),
          natural: natural,
        ),
    ];
    int aerosolDefaulted = 0;
    for (int i = 0; i < hours.length; i++) {
      if (model[i].dark && aodMissing(hours[i])) aerosolDefaulted++;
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
        naturalMean: naturalMean,
        naturalProvenance: applied.provenance,
        airglowEstimated: SolarFluxResolver.airglowDisclosable(applied),
      ),
      null,
    );
  }

  /// The flux the natural term runs on: [flux] for a finite place and a finite positive flux, else the
  /// reference (term exactly 1). A missing place is never guessed.
  static SolarFluxInput _usableFlux(double? latitude, double? longitude, SolarFluxInput? flux) {
    if (flux == null || latitude == null || longitude == null) return SolarFluxInput.reference;
    if (!latitude.isFinite || !longitude.isFinite) return SolarFluxInput.reference;
    if (!flux.f30.isFinite || flux.f30 <= 0) return SolarFluxInput.reference;
    return flux;
  }
}
