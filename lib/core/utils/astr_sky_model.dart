import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../engine/models/sky_state.dart';
import 'astr_zone_scale.dart';

/// Per-hour sky values. Built with [AstrSkyModel.hourQuality].
@immutable
class SkyHour {
  const SkyHour({
    required this.dark,
    required this.cloud,
    required this.rArt,
    required this.bMoon,
    required this.sqm,
    required this.nelm,
    required this.usable,
    required this.utility,
    required this.aerosolLoss,
    required this.rEq,
    this.natural = 1,
  });

  /// The Sun is at or below -18 degrees.
  final bool dark;

  /// Cloud cover as a fraction, 0 to 1.
  final double cloud;

  /// The artificial ratio the six states are chosen from: `G (n + r) - n` with the calibration on
  /// ([AstrSkyModel.calibratedRatios]), the raw zone ratio with it off.
  final double rArt;

  /// The scattered-moonlight ratio the states are chosen from: `G b` with the calibration on, the raw
  /// ratio with it off.
  final double bMoon;

  /// Effective sky brightness in mag/arcsec², less the calibration SQM offset (applied once, to the raw ratios).
  final double sqm;

  /// The REPORTED naked-eye limiting magnitude: the limit for [sqm] less [aerosolLoss], plus the calibration
  /// chart offset ([AstrSkyModel.chartOffsetMag]). The usable cutoff and the star-count utility read this scale.
  /// No state ratio does: see [rEq].
  final double nelm;

  final bool usable;

  /// Clear fraction times relative star count; 0 when not usable.
  final double utility;

  /// Limiting-magnitude loss from aerosol above the reference atmosphere, in magnitudes (0 or more).
  final double aerosolLoss;

  /// Transparency-equivalent total ratio: what [rArt] plus [bMoon] would have to be for the sky to
  /// give the limiting magnitude before the chart offset. Exactly `rArt + bMoon` (the calibrated ratios)
  /// when [aerosolLoss] is 0. Bookkeeping so the zone ladder can state the effect of haze on the stars.
  /// It is not light: [sqm] is never dimmed by extinction. It also carries the natural deviation
  /// `natural - 1`, which is exactly 0 at the convention. It never uses the chart offset, so no state
  /// depends on it.
  final double rEq;

  /// The natural term of this hour: a deviation from the 22.0 mag/arcsec² convention (1.0 is the
  /// convention). See [AstrSkyModel.naturalTerm].
  final double natural;
}

/// What limits the sky, from [AstrSkyModel.why].
@immutable
class SkyCause {
  const SkyCause(this.primary, this.lightLoss, this.moonLoss, [this.hazeLoss = 0]);

  /// `cloud`, `haze`, `moon`, `light` or `none`.
  final String primary;

  /// Limiting-magnitude loss from artificial light against a natural sky.
  final double lightLoss;

  /// Limiting-magnitude loss from the moon on top of the artificial sky.
  final double moonLoss;

  /// Limiting-magnitude loss from aerosol above [AstrSkyModel.aodReference].
  final double hazeLoss;
}

/// A run of hourly samples, `[start, end)`.
@immutable
class SkyWindow {
  const SkyWindow(this.start, this.end);
  final int start;
  final int end;

  @override
  bool operator ==(Object other) => other is SkyWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'SkyWindow($start, $end)';
}

/// The result for a night: a state and, when the best window speaks for the night, that window.
///
/// The window is null when no run is long enough and also when the best window covers less than
/// [AstrSkyModel.windowShareMin] of the dark hours; the state then comes from every dark hour.
@immutable
class NightSky {
  const NightSky(this.state, this.window);
  final SkyState state;
  final SkyWindow? window;
}

/// Astr sky synthesis v1.0.
///
/// Spec: `docs/astr_sky_synthesis.md`. Test vectors: `test/fixtures/astr_sky_model.vectors.json`.
/// The Python reference (`scripts/astr_sky.py`) must give the same results.
///
/// Calibration (2026-12-13), behind one switch, [calibrationEnabled]: two constants fixed in advance in
/// `docs/data/verdict/offset-confirmation-prereg.json` are applied as a calibration to Globe at Night
/// reports, not a physical explanation. The SQM offset is a brightness factor G on the TOTAL brightness:
/// [sqmEffective] subtracts it once (callers pass raw ratios) and the ratios the six states are chosen
/// from become `G (n + r) - n` and `G b` ([calibratedRatios]). The chart offset moves only the reported
/// limiting magnitude, the usable cutoff and the star-count utility; it is never an input to a ratio or a
/// state. State thresholds, zone edges, cloud thresholds and the stored zone are not changed. With the
/// switch off every offset is 0 and G is 1, and the results are bit for bit the earlier ones.
///
/// Everything is in natural units: 1.0 is the natural zenith sky brightness (22.0 mag/arcsec²).
abstract final class AstrSkyModel {
  static const double cloudUsableMax = 0.70;
  static const double cloudMilkyWayMax = 0.30;
  static const double cloudStarryMax = 0.50;
  static const double nelmUsableMin = 3.5;
  static const int minWindowHours = 2;

  /// The share of the dark hours a best window must cover to speak for the night: the golden major
  /// share, equal to `AstrLayout.major`. A proposal, not a measurement.
  static const double windowShareMin = 0.618;

  /// Limiting-magnitude loss below which a cause is not worth naming.
  static const double lossNoticeableMag = 0.25;

  /// Aerosol optical depth at 550 nm of the clean-air reference atmosphere, and the value used when
  /// the forecast has none. A proposal, not a measurement and not a typical value: real sites run
  /// from about 0.03 upward, so it is an optimistic bound for hazy places. The moonlight baseline
  /// and the stellar loss both sit at this value, so AOD equal to it changes nothing.
  static const double aodReference = 0.05;

  /// Aerosol optical depth above which the Krisciunas-Schaefer moonlight fit and the haze response
  /// are outside tested territory. A proposal, unverified. A value above it is never clamped. [aerosolInTestedRange]
  /// tells a caller; today only the HAZE readout says `Above tested range`, and the verdict does not.
  static const double aodTestedMax = 0.5;

  /// d log10 N / d m, from commonly cited all-sky star counts (unverified).
  static const double starCountSlope = 0.48;

  /// Sun altitude at or below which the sky is dark, in degrees.
  static const double sunAltitudeDark = -18;

  /// Solar-cycle airglow slope in mag per sfu of 10.7 cm flux (unverified). A proposal at the central
  /// value between Patat 2008 (A&A 481, 575, Table 4: 0.0017) and Noll 2012 (A&A 543, A92, Table 5:
  /// 0.0044), plus or minus 40 percent.
  static const double gammaMagPerSfu = 0.0028;

  /// Reference solar flux in sfu: the mean of cycles 19 to 23 (Noll 2012) (unverified). The airglow
  /// deviation is exactly 0 here.
  static const double fRef = 129;

  /// The natural term never drops below this (proposal).
  static const double naturalMin = 0.5;

  /// Switch-off constant for the adoption rule: false makes [deltaAirglow] 0.
  static const bool naturalEnableAirglow = true;

  /// Zodiacal light is dropped under D-21 (no lawful Leinert et al. 1998 table, see
  /// docs/data/natural/natural-term-decisions.json): only this switch-off constant exists, no table or geometry.
  static const bool naturalEnableZodiacal = false;

  /// Integrated starlight is dropped under D-21 for the same reason as [naturalEnableZodiacal].
  static const bool naturalEnableStarlight = false;

  /// The calibration switch (2026-12-13). False makes every offset 0 and G 1, so the model is the
  /// uncalibrated one exactly. Pinned to `docs/data/verdict/calibration-decisions.json` by the shared vectors.
  static const bool calibrationEnabled = true;

  /// SQM offset in mag/arcsec², subtracted from [sqmEffective]; a brightness factor [sqmBrightnessFactor]
  /// on the total. Exactly the constant frozen in `docs/data/verdict/offset-confirmation-prereg.json`
  /// (key `frozenConstants`). A calibration to observer reports, not a physical explanation.
  static const double sqmOffsetMag = 0.3104864043054718;

  /// Chart offset in magnitudes, added to the REPORTED limiting magnitude only: the readout, the usable
  /// cutoff [nelmUsableMin] and the star-count utility. Never an input to a ratio or a state. Frozen
  /// in `docs/data/verdict/offset-confirmation-prereg.json`.
  static const double chartOffsetMag = -0.21063229299089667;

  static const double _rayleighKSeaLevel = 0.1057;
  static const double _ozoneK = 0.016;
  static const double _tauToK = 1.0857;

  /// Station pressure over sea-level pressure, international standard atmosphere (below 11 km).
  static double pressureRatio(double elevationM) =>
      math.pow(1 - 2.25577e-5 * elevationM, 5.25588).toDouble();

  /// V-band extinction coefficient in mag per airmass.
  static double extinctionKV({double aod550 = 0, double elevationM = 0}) =>
      _rayleighKSeaLevel * pressureRatio(elevationM) + _ozoneK + _tauToK * math.max(aod550, 0);

  /// Krisciunas & Schaefer (1991) eq. 3.
  static double scatteringAirmass(double zenithDeg) {
    final double s = math.sin(_rad(zenithDeg));
    return math.pow(1 - 0.96 * s * s, -0.5).toDouble();
  }

  /// Moon phase angle in degrees (0 full, 180 new) from the illuminated fraction 0 to 1.
  static double phaseAngleFromIllumination(double illumination) =>
      _deg(math.acos((2 * illumination - 1).clamp(-1.0, 1.0)));

  /// Scattered moonlight in V mag/arcsec² (Krisciunas & Schaefer 1991). Infinity when the moon is down.
  static double moonBrightnessV({
    required double obsZenithDeg,
    required double moonZenithDeg,
    required double separationDeg,
    required double phaseAngleDeg,
    required double kV,
  }) {
    if (moonZenithDeg >= 90) return double.infinity;
    final double alpha = phaseAngleDeg.abs();
    final double m = -12.73 + 0.026 * alpha + 4e-9 * math.pow(alpha, 4); // eq. 9
    final double iStar = math.pow(10, -0.4 * (m + 16.57)).toDouble(); // eq. 8
    final double f = math.pow(10, 5.36) * (1.06 + math.pow(math.cos(_rad(separationDeg)), 2)) +
        math.pow(10, 6.15 - separationDeg / 40); // eq. 21
    final double xObs = scatteringAirmass(obsZenithDeg);
    final double xMoon = scatteringAirmass(moonZenithDeg);
    final double bNl = f *
        iStar *
        math.pow(10, -0.4 * kV * xMoon) *
        (1 - math.pow(10, -0.4 * kV * xObs)); // nanoLamberts
    return (20.7233 - math.log(bNl / 34.08)) / 0.92104; // Garstang 1986 eq. 19
  }

  /// Scattered moonlight in natural units (0 when the moon is below the horizon).
  static double moonRatio({
    required double obsZenithDeg,
    required double moonZenithDeg,
    required double separationDeg,
    required double phaseAngleDeg,
    required double kV,
  }) {
    final double v = moonBrightnessV(
      obsZenithDeg: obsZenithDeg,
      moonZenithDeg: moonZenithDeg,
      separationDeg: separationDeg,
      phaseAngleDeg: phaseAngleDeg,
      kV: kV,
    );
    if (v.isInfinite) return 0;
    return math.pow(10, 0.4 * (AstrZoneScale.referenceSqm - v)).toDouble();
  }

  /// Angle between two directions given as altitude and azimuth in degrees.
  static double angularSeparationDeg(double alt1, double az1, double alt2, double az2) {
    final double a1 = _rad(alt1);
    final double a2 = _rad(alt2);
    final double c = math.sin(a1) * math.sin(a2) + math.cos(a1) * math.cos(a2) * math.cos(_rad(az1 - az2));
    return _deg(math.acos(c.clamp(-1.0, 1.0)));
  }

  /// Solar-cycle airglow deviation from the 22.0 convention: `10^(0.4 γ (F30 - F_REF)) - 1`, where
  /// [f30] is the trailing 30-day mean of NOAA's 10.7 cm flux. Exactly 0 at [fRef].
  static double deltaAirglow(double f30) {
    if (!naturalEnableAirglow) return 0;
    return math.pow(10, 0.4 * gammaMagPerSfu * (f30 - fRef)).toDouble() - 1;
  }

  /// The natural term `n = max(naturalMin, 1 + deltaAirglow)`, a deviation from the 22.0 convention
  /// so the average natural sky is never counted twice. A null or non-finite flux is the reference
  /// ([fRef]), never zero flux, and gives exactly 1.
  static double naturalTerm(double? f30) {
    if (f30 == null || !f30.isFinite) return 1;
    return math.max(naturalMin, 1 + deltaAirglow(f30));
  }

  /// G = 10^(0.4 * [sqmOffsetMag]): the SQM offset as a brightness factor on the total, exactly 1 when
  /// the switch is off.
  static double get sqmBrightnessFactor {
    if (!calibrationEnabled) return 1;
    return math.pow(10, 0.4 * sqmOffsetMag).toDouble();
  }

  /// The `(rArt, bMoon)` the six states are chosen from: `(G (n + r) - n, G b)`, unchanged when the
  /// switch is off. [natural] is the natural term; 1 is the convention.
  static (double, double) calibratedRatios(double rArt, double bMoon, {double natural = 1}) {
    if (!calibrationEnabled) return (rArt, bMoon);
    final double g = sqmBrightnessFactor;
    return (g * (natural + rArt) - natural, g * bMoon);
  }

  /// Sky brightness of a total in natural units with no calibration offset: for ratios that are already
  /// calibrated (see [why]).
  static double _sqmWithoutOffset(double rArt, {double bMoon = 0, double bTwilight = 0, double natural = 1}) =>
      AstrZoneScale.referenceSqm -
      2.5 * _log10(natural + math.max(rArt, 0) + math.max(bMoon, 0) + math.max(bTwilight, 0));

  /// Effective sky brightness in mag/arcsec²: natural + artificial + moon + twilight, in natural units,
  /// less the calibration SQM offset (once). Callers pass RAW ratios. [natural] is the natural term; 1 is
  /// the convention.
  static double sqmEffective(double rArt, {double bMoon = 0, double bTwilight = 0, double natural = 1}) {
    final double sqm = _sqmWithoutOffset(rArt, bMoon: bMoon, bTwilight: bTwilight, natural: natural);
    if (!calibrationEnabled) return sqm;
    return sqm - sqmOffsetMag;
  }

  /// Limiting-magnitude loss at the zenith from aerosol above [aodReference]: `1.0857 * (AOD - ref)`,
  /// 0 at or below the reference. Only the excess is charged, because the zone scale and the
  /// naked-eye fit already include a reference atmosphere. Negative AOD counts as 0.
  static double aerosolLossMag(double aod550) => _tauToK * math.max(aod550 - aodReference, 0);

  /// True when [aod550] is at or below [aodTestedMax].
  static bool aerosolInTestedRange(double aod550) => aod550 <= aodTestedMax;

  /// Exact inverse of `AstrZoneScale.nelmFromSqm`: the sky brightness whose limiting magnitude is [nelm].
  static double sqmFromNelm(double nelm) =>
      5 * (4.316 - _log10(math.pow(10, (7.93 - nelm) / 5).toDouble() - 1));

  /// Naked-eye star count relative to a natural sky.
  static double relativeStarCount(double nelm) =>
      math.pow(10, starCountSlope * (nelm - AstrZoneScale.nelmFromSqm(AstrZoneScale.referenceSqm))).toDouble();

  /// Per-hour values from RAW ratios. [cloud] is a fraction 0 to 1. [aerosolLoss] (from [aerosolLossMag])
  /// is taken off the limiting magnitude only; `sqm` is never dimmed by extinction. [natural] is the
  /// natural term (see [naturalTerm]); 1 gives the earlier result bit for bit.
  ///
  /// With the calibration on: `sqm` carries the SQM offset (applied once, to the raw ratios); `rArt` and
  /// `bMoon` of the result carry the calibrated ratios the states are chosen from; `nelm` is the REPORTED
  /// limiting magnitude, the haze-reduced value plus [chartOffsetMag], and `usable` and `utility` read it;
  /// `rEq` never uses the chart-shifted value, so no state depends on the chart offset.
  static SkyHour hourQuality({
    required bool dark,
    required double cloud,
    required double rArt,
    required double bMoon,
    double aerosolLoss = 0,
    double natural = 1,
  }) {
    final double sqm = sqmEffective(rArt, bMoon: bMoon, natural: natural);
    // The limiting magnitude the state ladder is consistent with, and the reported scale (chart offset added).
    final double nelmSqm = AstrZoneScale.nelmFromSqm(sqm) - aerosolLoss;
    final double nelm = calibrationEnabled ? nelmSqm + chartOffsetMag : nelmSqm;
    final bool usable = dark && cloud <= cloudUsableMax && nelm >= nelmUsableMin;
    final double utility = usable ? (1 - cloud) * relativeStarCount(nelm) : 0;
    final (double, double) calibrated = calibratedRatios(rArt, bMoon, natural: natural);
    return SkyHour(
      dark: dark,
      cloud: cloud,
      rArt: calibrated.$1,
      bMoon: calibrated.$2,
      sqm: sqm,
      nelm: nelm,
      usable: usable,
      utility: utility,
      aerosolLoss: aerosolLoss,
      // Identical to the no-aerosol result when the loss is 0, bit for bit. The natural deviation
      // `natural - 1` is exactly 0 at the convention; with a loss it is already carried through sqm.
      // Built from nelmSqm, never from the chart-shifted nelm.
      rEq: aerosolLoss == 0
          ? math.max(0, calibrated.$1 + calibrated.$2 + (natural - 1))
          : AstrZoneScale.ratioFromSqm(sqmFromNelm(nelmSqm)),
      natural: natural,
    );
  }

  /// The run of usable hours with the greatest summed utility, or null. Ties go to the earlier run.
  static SkyWindow? bestWindow(List<SkyHour> hours, {int minHours = minWindowHours}) {
    SkyWindow? best;
    double bestUtility = 0;
    int i = 0;
    while (i < hours.length) {
      if (!hours[i].usable) {
        i++;
        continue;
      }
      int j = i;
      double total = 0;
      while (j < hours.length && hours[j].usable) {
        total += hours[j].utility;
        j++;
      }
      if (j - i >= minHours && total > bestUtility) {
        best = SkyWindow(i, j);
        bestUtility = total;
      }
      i = j;
    }
    return best;
  }

  /// One of the six sky states from the cloud fraction, the artificial ratio and artificial + moon ratio.
  static SkyState skyState({required double cloud, required double rArt, required double rEff}) {
    if (cloud > cloudUsableMax) return SkyState.cloudy;
    final int baseZone = AstrZoneScale.zoneFromRatio(rArt);
    int z = AstrZoneScale.zoneFromRatio(rEff);
    if (z == 9 && baseZone < 9) z = 8; // the moon can make the sky poor but never "too much light"
    if (z == 9) return SkyState.tooMuchLight;
    SkyState state;
    if (z == 8) {
      state = SkyState.fewStars;
    } else if (z >= 6) {
      state = SkyState.planetsVisible;
    } else if (z >= 4) {
      state = SkyState.starrySkies;
    } else {
      state = SkyState.milkyWayVisible;
    }
    if (state == SkyState.milkyWayVisible && cloud > cloudMilkyWayMax) state = SkyState.starrySkies;
    if (state == SkyState.starrySkies && cloud > cloudStarryMax) state = SkyState.planetsVisible;
    return state;
  }

  /// What limits the sky. Cloud is named when it makes the state cloudy or caps it, then haze (an
  /// [aerosolLoss] of at least [lossNoticeableMag] that is larger than both the moon and light losses),
  /// then moon, then light. The state is judged with [rEq] (the transparency-equivalent ratio) when
  /// given, else [rEff]. [natural] is the natural term of the hours: the three losses are measured
  /// against that natural sky. The ratios are an hour's (or a mean of hours') already calibrated ratios,
  /// so the losses are measured without the SQM offset: it is never subtracted a second time. The haze
  /// rule is a proposal until validated.
  static SkyCause why({
    required double cloud,
    required double rArt,
    required double rEff,
    double aerosolLoss = 0,
    double? rEq,
    double natural = 1,
  }) {
    final double rState = rEq ?? rEff;
    final SkyState state = skyState(cloud: cloud, rArt: rArt, rEff: rState);
    final bool capped = state == SkyState.cloudy || state != skyState(cloud: 0, rArt: rArt, rEff: rState);
    final double nelmNatural = AstrZoneScale.nelmFromSqm(_sqmWithoutOffset(0, natural: natural));
    final double nelmArt = AstrZoneScale.nelmFromSqm(_sqmWithoutOffset(rArt, natural: natural));
    final double nelmAll = AstrZoneScale.nelmFromSqm(_sqmWithoutOffset(rEff, natural: natural));
    final double lightLoss = nelmNatural - nelmArt;
    final double moonLoss = nelmArt - nelmAll;
    final double hazeLoss = aerosolLoss;
    String primary;
    if (capped) {
      primary = 'cloud';
    } else if (hazeLoss >= lossNoticeableMag && hazeLoss > moonLoss && hazeLoss > lightLoss) {
      primary = 'haze';
    } else if (moonLoss >= lossNoticeableMag && moonLoss > lightLoss) {
      primary = 'moon';
    } else if (lightLoss >= lossNoticeableMag) {
      primary = 'light';
    } else {
      primary = 'none';
    }
    return SkyCause(primary, lightLoss, moonLoss, hazeLoss);
  }

  /// State for a night of hourly samples, or null when there is no astronomical night.
  ///
  /// The best window speaks for the night only when it covers at least [windowShareMin] of the dark
  /// hours. Otherwise (and when there is no window) the state comes from the mean over every dark
  /// hour and the returned window is null.
  static NightSky? nightState(List<SkyHour> hours) {
    final List<SkyHour> dark = hours.where((SkyHour h) => h.dark).toList();
    if (dark.isEmpty) return null;
    final SkyWindow? best = bestWindow(hours);
    final SkyWindow? window = best != null && (best.end - best.start) / dark.length >= windowShareMin ? best : null;
    final List<SkyHour> span = window != null ? hours.sublist(window.start, window.end) : dark;
    final double n = span.length.toDouble();
    final double cloud = span.fold<double>(0, (double a, SkyHour h) => a + h.cloud) / n;
    final double rArt = span.fold<double>(0, (double a, SkyHour h) => a + h.rArt) / n;
    final double rEff = span.fold<double>(0, (double a, SkyHour h) => a + h.rEq) / n;
    return NightSky(skyState(cloud: cloud, rArt: rArt, rEff: rEff), window);
  }

  /// State for the "right now" chip. Null when the Sun is not below -18 degrees.
  static SkyState? instantState(SkyHour hour) {
    if (!hour.dark) return null;
    return skyState(cloud: hour.cloud, rArt: hour.rArt, rEff: hour.rEq);
  }

  /// (dark hours with the moon up, dark hours with the moon down).
  static (int, int) moonHours(List<bool> dark, List<double> moonAltitudes) {
    int up = 0;
    int down = 0;
    for (int i = 0; i < dark.length && i < moonAltitudes.length; i++) {
      if (!dark[i]) continue;
      if (moonAltitudes[i] > 0) {
        up++;
      } else {
        down++;
      }
    }
    return (up, down);
  }

  static double _rad(double deg) => deg * math.pi / 180;
  static double _deg(double rad) => rad * 180 / math.pi;
  static double _log10(double x) => math.log(x) / math.ln10;
}
