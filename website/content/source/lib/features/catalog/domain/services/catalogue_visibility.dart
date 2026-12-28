// Scores one object over one selected night (D-13, D-15, D-16, D-17; docs/planets-sky.mdx,
// "Object visibility"). It is a pure function of three typed inputs that a presentation provider
// assembles: the object's altitude samples (CatalogueTrajectory), one compatible visual magnitude, and
// the night's hourly sky (the keyed SkySampleSet that gives Home its verdict). It reads no clock, calls no
// service and knows no provider; the reference instant is an argument.
//
// The reference implementation is scripts/astr_object_visibility.py and the shared cases are
// docs/data/object-visibility-vectors.json. All three implementations (Python, this file and the web port)
// must give identical intervals: times are integer milliseconds and a transition between two samples is
// rounded as floor(x + 0.5).
import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../../../core/utils/astr_sky_model.dart';

const int _minuteMs = 60000;
const int _hourMs = 3600000;
const int _dayMs = 86400000;

/// What kind of object is scored. It decides which evidence applies, never the brightness.
enum CatalogueVisibilityFamily {
  /// A star: dark-sky rule only.
  star,

  /// A planet: dark-sky rule, plus the conservative bright-planet nautical-twilight estimate.
  planet,

  /// The Moon: dark-sky rule.
  moon,

  /// An asteroid: dark-sky rule on an apparent magnitude estimated from its orbit (flagged).
  asteroid,

  /// A comet: an extended source, so no naked-eye verdict from a total magnitude.
  comet,

  /// A deep-sky object: an extended source, so no naked-eye verdict from an integrated magnitude.
  deepSky,

  /// A satellite: its own visibility rules (Phase 17); never scored here.
  satellite,

  /// The Sun: daytime solar visibility is excluded.
  sun,
}

/// Which brightness a magnitude is. Only [visualApparent] is compared with the sky's limiting magnitude.
enum CatalogueMagnitudeKind {
  visualApparent,
  absolute,
  cometTotal,
  integratedExtended,
  otherBand,
  unknown
}

/// One brightness for the night, in magnitudes. Absolute H, comet M1, an integrated extended-source
/// magnitude and any band that is not visual are kept as such and are never compared with the limit.
final class CatalogueVisibilityMagnitude extends Equatable {
  const CatalogueVisibilityMagnitude(
      {required this.value, required this.kind, this.estimated = false});

  /// A compatible visual apparent magnitude; [estimated] is true when a model, not a source, gave it.
  const CatalogueVisibilityMagnitude.visual(double this.value,
      {this.estimated = false})
      : kind = CatalogueMagnitudeKind.visualApparent;

  /// No brightness is known.
  const CatalogueVisibilityMagnitude.unknown()
      : value = null,
        kind = CatalogueMagnitudeKind.unknown,
        estimated = false;

  final double? value;
  final CatalogueMagnitudeKind kind;
  final bool estimated;

  @override
  List<Object?> get props => <Object?>[value, kind, estimated];
}

/// The typed reason a visibility is not scored. Position, orbit, brightness and zone are named in that
/// order when more than one applies.
enum CatalogueVisibilityCause {
  /// The position model does not cover the object.
  unsupportedPosition,

  /// The orbit solution is outside its validity for the night.
  staleOrbit,

  /// The altitude samples are incomplete, out of order, not finite or do not cover the night.
  calculationFailed,

  /// No magnitude is known: position and timing only.
  unknownBrightness,

  /// The magnitude is not a visual apparent magnitude of a point source (H, M1, integrated, other band).
  incompatibleBrightness,

  /// The family has no naked-eye model here (the Sun, satellites).
  unsupportedFamily,

  /// The Astr Zone is unavailable.
  unavailableZone,

  /// The hourly sky could not be built, or does not cover the night.
  skyUnavailable,

  /// No hour of the night is dark, and no bright-planet twilight estimate applies.
  noAstronomicalNight,
}

/// Why a visibility reads as it does at a reference instant.
enum CatalogueVisibilityStatus {
  /// At least one suitable interval is left in the evaluated interval: [CatalogueVisibility.tier] is set.
  rated,

  /// Complete evidence and no clear-sky interval left: the sky and the geometry rule it out.
  notVisible,

  /// A clear-sky interval is left and usable forecast cloud rules all of it out.
  tooCloudy,

  /// A suitable window has passed and none is left.
  ended,

  /// Not scored: see [CatalogueVisibility.cause].
  unavailable,
}

/// Asteria-style ladder, strict: more than 60 strong minutes, more than 30 strong, more than 60 usable,
/// more than 30 usable, any positive usable time.
enum CatalogueVisibilityTier { excellent, good, fair, poor, veryPoor }

/// A strong interval meets the strong limits; a usable one the usable limits. Strong time is also usable.
enum CatalogueVisibilityStrength { strong, usable }

/// The altitude of the object at one instant. Samples are taken exactly: nothing is read from a neighbour.
@immutable
final class CatalogueGeometrySample extends Equatable {
  const CatalogueGeometrySample(this.utc, this.altitudeDegrees);

  final DateTime utc;
  final double altitudeDegrees;

  @override
  List<Object?> get props => <Object?>[utc, altitudeDegrees];
}

/// An object's altitude over the night with its own spacing: 15 minutes for an engine curve and five for a
/// small body. A gap longer than [step] is a missing sample and is never bridged.
@immutable
final class CatalogueVisibilityGeometry extends Equatable {
  CatalogueVisibilityGeometry(
      {required this.step, required Iterable<CatalogueGeometrySample> samples})
      : samples = List<CatalogueGeometrySample>.unmodifiable(samples);

  final Duration step;
  final List<CatalogueGeometrySample> samples;

  @override
  List<Object?> get props => <Object?>[step, samples];
}

/// One hour of the night's sky, `[start, start + 1 h)`, as the keyed sky samples give it. [dark] is the Sun
/// at or below -18 degrees at mid-hour; [limitingMagnitude] already includes the Zone, the Moon and the
/// aerosol and excludes twilight; [cloudFraction] is null when the forecast has no value for the hour.
@immutable
final class CatalogueSkyHour extends Equatable {
  const CatalogueSkyHour({
    required this.start,
    required this.dark,
    required this.sunAltitudeDegrees,
    required this.limitingMagnitude,
    required this.cloudFraction,
  });

  final DateTime start;
  final bool dark;
  final double sunAltitudeDegrees;
  final double limitingMagnitude;
  final double? cloudFraction;

  @override
  List<Object?> get props => <Object?>[
        start,
        dark,
        sunAltitudeDegrees,
        limitingMagnitude,
        cloudFraction
      ];
}

/// Everything the scorer reads for one object over one night. Geometry or the sky may instead carry the
/// typed reason there is none.
@immutable
final class CatalogueVisibilityInput {
  const CatalogueVisibilityInput({
    required this.nightStart,
    required this.nightEnd,
    required this.family,
    required this.magnitude,
    this.geometry,
    this.geometryCause,
    this.sky,
    this.skyCause,
  });

  /// The selected observing night, UTC.
  final DateTime nightStart;
  final DateTime nightEnd;
  final CatalogueVisibilityFamily family;
  final CatalogueVisibilityMagnitude magnitude;
  final CatalogueVisibilityGeometry? geometry;

  /// Why there is no geometry, when there is none. Absent with no geometry means a failed calculation.
  final CatalogueVisibilityCause? geometryCause;

  /// The night's hours, consecutive and one hour each.
  final List<CatalogueSkyHour>? sky;

  /// Why there is no sky, when there is none. Absent with no sky means the sky is unavailable.
  final CatalogueVisibilityCause? skyCause;
}

/// A continuous viewing window, `[start, end)`.
@immutable
final class CatalogueVisibilityWindow extends Equatable {
  const CatalogueVisibilityWindow({
    required this.start,
    required this.end,
    required this.strength,
    this.twilightEstimate = false,
  });

  final DateTime start;
  final DateTime end;
  final CatalogueVisibilityStrength strength;

  /// Some of the window is the bright-planet nautical-twilight estimate, not a dark-sky window.
  final bool twilightEstimate;

  Duration get duration => end.difference(start);

  /// Half-open: the window is under way at [reference] when it has started and not ended.
  bool isOngoingAt(DateTime reference) {
    final DateTime t = reference.toUtc();
    return !t.isBefore(start) && t.isBefore(end);
  }

  @override
  List<Object?> get props => <Object?>[start, end, strength, twilightEstimate];
}

/// Whether the clock label names a start or an end.
enum CatalogueVisibilityClockKind { from, until }

/// The observer's local time of the chosen window: "from" before it starts, "until" while it is active.
@immutable
final class CatalogueVisibilityClock extends Equatable {
  const CatalogueVisibilityClock(
      {required this.kind,
      required this.hour,
      required this.minute,
      required this.dayOffset});

  final CatalogueVisibilityClockKind kind;
  final int hour;
  final int minute;

  /// Local calendar days from the reference's local day to the labelled instant.
  final int dayOffset;

  @override
  List<Object?> get props => <Object?>[kind, hour, minute, dayOffset];
}

/// The observer's UTC offset at an instant, from the real clock of the selected place (DST included).
typedef ObserverUtcOffset = Duration Function(DateTime utc);

/// The one typed result a row and the detail page share (D-15).
@immutable
final class CatalogueVisibility extends Equatable {
  const CatalogueVisibility({
    required this.status,
    required this.reference,
    this.cause,
    this.tier,
    this.strongDuration = Duration.zero,
    this.usableDuration = Duration.zero,
    this.strongWindows = const <CatalogueVisibilityWindow>[],
    this.usableWindows = const <CatalogueVisibilityWindow>[],
    this.window,
    this.windowOngoing = false,
    this.cloudIncluded,
    this.twilightEstimate = false,
    this.endedAt,
    this.magnitudeEstimated = false,
  });

  final CatalogueVisibilityStatus status;

  /// The instant the intervals were projected at.
  final DateTime reference;

  /// The reason, when [status] is [CatalogueVisibilityStatus.unavailable].
  final CatalogueVisibilityCause? cause;

  /// The rating of the evaluated interval, when [status] is [CatalogueVisibilityStatus.rated].
  final CatalogueVisibilityTier? tier;

  /// Total strong and total usable time left in the evaluated interval (usable includes strong).
  final Duration strongDuration;
  final Duration usableDuration;

  /// The disjoint windows that make up each total, clipped to the evaluated interval.
  final List<CatalogueVisibilityWindow> strongWindows;
  final List<CatalogueVisibilityWindow> usableWindows;

  /// The chosen window: strong first, then one under way, then the longest, then the earliest. Separate
  /// from [tier].
  final CatalogueVisibilityWindow? window;
  final bool windowOngoing;

  /// Whether usable forecast cloud was part of the answer. False is a clear-sky estimate with the clouds
  /// not included; null when no scored interval depends on it.
  final bool? cloudIncluded;

  /// Some of the usable time is the bright-planet twilight estimate.
  final bool twilightEstimate;

  /// The end of the last suitable window that has passed, when [status] is [CatalogueVisibilityStatus.ended].
  final DateTime? endedAt;

  /// The magnitude behind the verdict was estimated by a model.
  final bool magnitudeEstimated;

  /// The window's local label: "until" the end while it is active, otherwise "from" its start. "From"
  /// rounds up to the minute and "until" rounds down, so the label never claims time outside the window.
  CatalogueVisibilityClock? clock(ObserverUtcOffset offsetAt) {
    final CatalogueVisibilityWindow? w = window;
    if (w == null) return null;
    final bool until = windowOngoing;
    final int exact = (until ? w.end : w.start).millisecondsSinceEpoch;
    final int rounded = until
        ? _floorDiv(exact, _minuteMs) * _minuteMs
        : -_floorDiv(-exact, _minuteMs) * _minuteMs;
    final DateTime instant =
        DateTime.fromMillisecondsSinceEpoch(rounded, isUtc: true);
    final (int, int, int) parts =
        _localParts(rounded, offsetAt(instant).inMinutes);
    final int referenceDay = _localParts(reference.millisecondsSinceEpoch,
            offsetAt(reference.toUtc()).inMinutes)
        .$3;
    return CatalogueVisibilityClock(
      kind: until
          ? CatalogueVisibilityClockKind.until
          : CatalogueVisibilityClockKind.from,
      hour: parts.$1,
      minute: parts.$2,
      dayOffset: parts.$3 - referenceDay,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        status,
        reference,
        cause,
        tier,
        strongDuration,
        usableDuration,
        strongWindows,
        usableWindows,
        window,
        windowOngoing,
        cloudIncluded,
        twilightEstimate,
        endedAt,
        magnitudeEstimated,
      ];
}

(int, int, int) _localParts(int utcMs, int offsetMinutes) {
  final int local = utcMs + offsetMinutes * _minuteMs;
  return (
    _floorDiv(local, _hourMs) % 24,
    _floorDiv(local, _minuteMs) % 60,
    _floorDiv(local, _dayMs)
  );
}

int _floorDiv(int a, int b) {
  final int q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}

/// A classified interval in integer milliseconds; [twilight] marks the bright-planet estimate.
final class _Span {
  _Span(this.start, this.end, {required this.twilight});
  int start;
  int end;
  bool twilight;
}

final class _Layer {
  final List<_Span> strong = <_Span>[];
  final List<_Span> usable = <_Span>[];
}

/// The classified intervals of one object over one night, independent of the display time. Project them at a
/// reference instant with [at]; a row, the detail page and a later reference all read the same object.
final class CatalogueVisibilityClassification {
  CatalogueVisibilityClassification._({
    required this.nightStart,
    required this.nightEnd,
    required this.magnitudeEstimated,
    required this.cause,
    _Layer? clear,
    _Layer? forecast,
    bool cloudMissing = false,
    CatalogueVisibility Function(DateTime reference)? projection,
  })  : _clear = clear,
        _forecast = forecast,
        _cloudMissing = cloudMissing,
        _projection = projection;

  /// A night whose answer at a reference instant is computed by a rule of its own, in the same
  /// [CatalogueVisibility] words, instead of by `classify`. An event with a fixed contact interval (a lunar
  /// eclipse) is rated on how much of that interval is observable, not on the star scorer's limits.
  ///
  /// Additive: `classify` and the scorer's thresholds are untouched, so the shared scorer vectors are
  /// unaffected. [projection] receives the reference as a UTC instant and must return a result whose
  /// [CatalogueVisibility.reference] is that instant.
  factory CatalogueVisibilityClassification.projected({
    required DateTime nightStart,
    required DateTime nightEnd,
    required CatalogueVisibility Function(DateTime reference) projection,
  }) =>
      CatalogueVisibilityClassification._(
        nightStart: nightStart.toUtc(),
        nightEnd: nightEnd.toUtc(),
        magnitudeEstimated: false,
        cause: null,
        projection: projection,
      );

  /// Classifies the night. The result is never an assumption: missing or unsupported evidence is a [cause].
  factory CatalogueVisibilityClassification.classify(
      CatalogueVisibilityInput input) {
    final bool estimated = input.magnitude.estimated;
    CatalogueVisibilityClassification unavailable(
            CatalogueVisibilityCause cause) =>
        CatalogueVisibilityClassification._(
          nightStart: input.nightStart.toUtc(),
          nightEnd: input.nightEnd.toUtc(),
          magnitudeEstimated: estimated,
          cause: cause,
        );

    final int nightStart = input.nightStart.toUtc().millisecondsSinceEpoch;
    final int nightEnd = input.nightEnd.toUtc().millisecondsSinceEpoch;
    final CatalogueVisibilityFamily family = input.family;
    if (family == CatalogueVisibilityFamily.sun ||
        family == CatalogueVisibilityFamily.satellite) {
      return unavailable(CatalogueVisibilityCause.unsupportedFamily);
    }
    final CatalogueVisibilityGeometry? geometry = input.geometry;
    if (geometry == null) {
      return unavailable(
          input.geometryCause ?? CatalogueVisibilityCause.calculationFailed);
    }
    if (nightEnd <= nightStart) {
      return unavailable(CatalogueVisibilityCause.noAstronomicalNight);
    }

    final int stepMs = geometry.step.inMilliseconds;
    final List<(int, double)> samples = <(int, double)>[
      for (final CatalogueGeometrySample s in geometry.samples)
        (s.utc.toUtc().millisecondsSinceEpoch, s.altitudeDegrees),
    ];
    bool geometryValid = stepMs > 0 &&
        samples.length >= 2 &&
        samples.every(((int, double) s) => s.$2.isFinite);
    if (geometryValid) {
      for (int i = 1; i < samples.length; i++) {
        final int d = samples[i].$1 - samples[i - 1].$1;
        if (d <= 0 || d > stepMs) {
          geometryValid = false;
          break;
        }
      }
    }
    geometryValid = geometryValid &&
        samples.first.$1 <= nightStart &&
        samples.last.$1 >= nightEnd;
    if (!geometryValid) {
      return unavailable(CatalogueVisibilityCause.calculationFailed);
    }

    final double? value = input.magnitude.value;
    if (value == null || !value.isFinite) {
      return unavailable(CatalogueVisibilityCause.unknownBrightness);
    }
    if (input.magnitude.kind != CatalogueMagnitudeKind.visualApparent ||
        family == CatalogueVisibilityFamily.deepSky ||
        family == CatalogueVisibilityFamily.comet) {
      return unavailable(CatalogueVisibilityCause.incompatibleBrightness);
    }

    final List<CatalogueSkyHour>? hours = input.sky;
    if (hours == null) {
      return unavailable(
          input.skyCause ?? CatalogueVisibilityCause.skyUnavailable);
    }
    for (final CatalogueSkyHour h in hours) {
      final double? c = h.cloudFraction;
      if (!h.sunAltitudeDegrees.isFinite ||
          !h.limitingMagnitude.isFinite ||
          (c != null && !(c.isFinite && c >= 0 && c <= 1))) {
        return unavailable(CatalogueVisibilityCause.skyUnavailable);
      }
    }
    if (hours.isEmpty) {
      return unavailable(CatalogueVisibilityCause.skyUnavailable);
    }
    final int skyStart = hours.first.start.toUtc().millisecondsSinceEpoch;
    for (int i = 1; i < hours.length; i++) {
      if (hours[i].start.toUtc().millisecondsSinceEpoch !=
          skyStart + i * _hourMs) {
        return unavailable(CatalogueVisibilityCause.skyUnavailable);
      }
    }
    if (skyStart > nightStart || skyStart + hours.length * _hourMs < nightEnd) {
      return unavailable(CatalogueVisibilityCause.skyUnavailable);
    }

    final bool planetTwilight = family == CatalogueVisibilityFamily.planet &&
        value <= twilightMagnitudeAtMost;
    bool anyDark = false;
    bool anyTwilight = false;
    for (int i = 0; i < hours.length; i++) {
      final int s = skyStart + i * _hourMs;
      if (s < nightEnd && s + _hourMs > nightStart) {
        anyDark = anyDark || hours[i].dark;
        anyTwilight =
            anyTwilight || hours[i].sunAltitudeDegrees <= twilightSunAtMost;
      }
    }
    if (!anyDark && !(planetTwilight && anyTwilight)) {
      return unavailable(CatalogueVisibilityCause.noAstronomicalNight);
    }

    final Set<int> markSet = <int>{nightStart, nightEnd};
    for (final (int, double) s in samples) {
      if (s.$1 > nightStart && s.$1 < nightEnd) markSet.add(s.$1);
    }
    for (int i = 0; i <= hours.length; i++) {
      final int t = skyStart + i * _hourMs;
      if (t > nightStart && t < nightEnd) markSet.add(t);
    }
    final List<int> marks = markSet.toList()..sort();

    final _Layer clear = _Layer();
    final _Layer forecast = _Layer();
    bool cloudMissing = false;
    int span = 0;
    for (int m = 0; m + 1 < marks.length; m++) {
      final int a = marks[m];
      final int b = marks[m + 1];
      while (samples[span + 1].$1 < b) {
        span++;
      }
      final (int t0, double a0) = samples[span];
      final (int t1, double a1) = samples[span + 1];
      final double altA = a0 + (a1 - a0) * ((a - t0) / (t1 - t0));
      final double altB = a0 + (a1 - a0) * ((b - t0) / (t1 - t0));
      final CatalogueSkyHour hour = hours[(a - skyStart) ~/ _hourMs];
      final double? cloud = hour.cloudFraction;
      (int, int)? usablePiece;
      (int, int)? strongPiece;
      bool twilight = false;
      if (hour.dark) {
        final double margin = hour.limitingMagnitude - value;
        if (margin >= usableMarginAtLeast) {
          usablePiece =
              _above(a, b, altA, altB, usableAltitudeAbove, strict: true);
        }
        if (margin >= strongMarginAtLeast) {
          strongPiece =
              _above(a, b, altA, altB, strongAltitudeAbove, strict: true);
        }
      } else if (planetTwilight &&
          hour.sunAltitudeDegrees <= twilightSunAtMost) {
        usablePiece =
            _above(a, b, altA, altB, twilightAltitudeAtLeast, strict: false);
        twilight = true;
      }
      _add(clear.usable, usablePiece, twilight);
      _add(clear.strong, strongPiece, false);
      if (usablePiece != null && cloud == null) cloudMissing = true;
      if (cloud != null) {
        if (cloud <= usableCloudAtMost) {
          _add(forecast.usable, usablePiece, twilight);
        }
        if (cloud <= strongCloudAtMost) {
          _add(forecast.strong, strongPiece, false);
        }
      }
    }
    return CatalogueVisibilityClassification._(
      nightStart: input.nightStart.toUtc(),
      nightEnd: input.nightEnd.toUtc(),
      magnitudeEstimated: estimated,
      cause: null,
      clear: clear,
      forecast: forecast,
      cloudMissing: cloudMissing,
    );
  }

  final DateTime nightStart;
  final DateTime nightEnd;
  final bool magnitudeEstimated;

  /// Set when the evidence is not enough to score the object.
  final CatalogueVisibilityCause? cause;

  final _Layer? _clear;
  final _Layer? _forecast;
  final bool _cloudMissing;
  final CatalogueVisibility Function(DateTime reference)? _projection;

  /// Thresholds. The cloud limits are the sky model's own; the rest are proposals (docs/planets-sky.mdx).
  static const double usableAltitudeAbove = 10;
  static const double strongAltitudeAbove = 30;
  static const double usableMarginAtLeast = 0;
  static const double strongMarginAtLeast = 1;
  static const double usableCloudAtMost = AstrSkyModel.cloudUsableMax;
  static const double strongCloudAtMost = AstrSkyModel.cloudStarryMax;
  static const double twilightSunAtMost = -12;
  static const double twilightMagnitudeAtMost = 0;
  static const double twilightAltitudeAtLeast = 10;

  /// The part of `[a, b]` where a linearly changing altitude is above (strict) or at least (not strict)
  /// [level]. The crossing is rounded to the nearest millisecond.
  static (int, int)? _above(
      int a, int b, double altA, double altB, double level,
      {required bool strict}) {
    final bool okA = strict ? altA > level : altA >= level;
    final bool okB = strict ? altB > level : altB >= level;
    if (okA && okB) return (a, b);
    if (!okA && !okB) return null;
    final double f = (level - altA) / (altB - altA);
    final int t = math.min(math.max((a + f * (b - a) + 0.5).floor(), a), b);
    return okA ? (a, t) : (t, b);
  }

  static void _add(List<_Span> spans, (int, int)? piece, bool twilight) {
    if (piece == null || piece.$2 <= piece.$1) return;
    if (spans.isNotEmpty && spans.last.end == piece.$1) {
      spans.last.end = piece.$2;
      spans.last.twilight = spans.last.twilight || twilight;
    } else {
      spans.add(_Span(piece.$1, piece.$2, twilight: twilight));
    }
  }

  static List<_Span> _clip(List<_Span> spans, int lo, int hi) {
    final List<_Span> out = <_Span>[];
    for (final _Span s in spans) {
      final int s2 = math.max(s.start, lo);
      final int e2 = math.min(s.end, hi);
      if (e2 > s2) out.add(_Span(s2, e2, twilight: s.twilight));
    }
    return out;
  }

  static int _total(List<_Span> spans) =>
      spans.fold<int>(0, (int sum, _Span s) => sum + (s.end - s.start));

  static CatalogueVisibilityTier? _tier(int strong, int usable) {
    if (strong > 60 * _minuteMs) return CatalogueVisibilityTier.excellent;
    if (strong > 30 * _minuteMs) return CatalogueVisibilityTier.good;
    if (usable > 60 * _minuteMs) return CatalogueVisibilityTier.fair;
    if (usable > 30 * _minuteMs) return CatalogueVisibilityTier.poor;
    if (usable > 0) return CatalogueVisibilityTier.veryPoor;
    return null;
  }

  CatalogueVisibilityWindow _window(
          _Span s, CatalogueVisibilityStrength strength) =>
      CatalogueVisibilityWindow(
        start: DateTime.fromMillisecondsSinceEpoch(s.start, isUtc: true),
        end: DateTime.fromMillisecondsSinceEpoch(s.end, isUtc: true),
        strength: strength,
        twilightEstimate: s.twilight,
      );

  /// The visibility at [reference]: the evaluated interval is what is left of the night from the reference
  /// (the whole night when the reference is before it). A selected date and time is the reference, never
  /// "now" for another day.
  CatalogueVisibility at(DateTime reference) {
    final DateTime ref = reference.toUtc();
    final CatalogueVisibility Function(DateTime reference)? projection = _projection;
    if (projection != null) return projection(ref);
    final CatalogueVisibilityCause? why = cause;
    if (why != null) {
      return CatalogueVisibility(
          status: CatalogueVisibilityStatus.unavailable,
          reference: ref,
          cause: why,
          magnitudeEstimated: magnitudeEstimated);
    }
    final int night0 = nightStart.millisecondsSinceEpoch;
    final int night1 = nightEnd.millisecondsSinceEpoch;
    final int refMs = ref.millisecondsSinceEpoch;
    final _Layer clear = _clear!;
    final _Layer layer = _cloudMissing ? clear : _forecast!;
    final int lo = math.max(refMs, night0);
    final bool left = lo < night1;
    final List<_Span> strongR =
        left ? _clip(layer.strong, lo, night1) : <_Span>[];
    final List<_Span> usableR =
        left ? _clip(layer.usable, lo, night1) : <_Span>[];
    final List<_Span> clearR =
        left ? _clip(clear.usable, lo, night1) : <_Span>[];
    final List<_Span> past = refMs > night0
        ? _clip(layer.usable, night0, math.min(refMs, night1))
        : <_Span>[];

    if (usableR.isNotEmpty) {
      final bool hasStrong = strongR.isNotEmpty;
      final List<_Span> pool = hasStrong ? strongR : usableR;
      final CatalogueVisibilityStrength strength = hasStrong
          ? CatalogueVisibilityStrength.strong
          : CatalogueVisibilityStrength.usable;
      final List<_Span> ongoing =
          pool.where((_Span s) => s.start <= refMs).toList();
      final _Span chosen;
      if (ongoing.isNotEmpty) {
        chosen = ongoing.first;
      } else {
        chosen = (List<_Span>.of(pool)
              ..sort((_Span x, _Span y) {
                final int byLength =
                    (y.end - y.start).compareTo(x.end - x.start);
                return byLength != 0 ? byLength : x.start.compareTo(y.start);
              }))
            .first;
      }
      return CatalogueVisibility(
        status: CatalogueVisibilityStatus.rated,
        reference: ref,
        tier: _tier(_total(strongR), _total(usableR)),
        strongDuration: Duration(milliseconds: _total(strongR)),
        usableDuration: Duration(milliseconds: _total(usableR)),
        strongWindows: <CatalogueVisibilityWindow>[
          for (final _Span s in strongR)
            _window(s, CatalogueVisibilityStrength.strong)
        ],
        usableWindows: <CatalogueVisibilityWindow>[
          for (final _Span s in usableR)
            _window(s, CatalogueVisibilityStrength.usable)
        ],
        window: _window(chosen, strength),
        windowOngoing: ongoing.isNotEmpty,
        cloudIncluded: !_cloudMissing,
        twilightEstimate: usableR.any((_Span s) => s.twilight),
        magnitudeEstimated: magnitudeEstimated,
      );
    }
    if (!_cloudMissing && clearR.isNotEmpty) {
      return CatalogueVisibility(
          status: CatalogueVisibilityStatus.tooCloudy,
          reference: ref,
          cloudIncluded: true,
          magnitudeEstimated: magnitudeEstimated);
    }
    if (past.isNotEmpty) {
      return CatalogueVisibility(
        status: CatalogueVisibilityStatus.ended,
        reference: ref,
        cloudIncluded: !_cloudMissing,
        endedAt:
            DateTime.fromMillisecondsSinceEpoch(past.last.end, isUtc: true),
        magnitudeEstimated: magnitudeEstimated,
      );
    }
    return CatalogueVisibility(
        status: CatalogueVisibilityStatus.notVisible,
        reference: ref,
        magnitudeEstimated: magnitudeEstimated);
  }

  /// The clear-sky and forecast intervals as epoch milliseconds, for the shared vectors and for tests:
  /// `[start, end, twilight]` per interval.
  Map<String, Object?> debugIntervals() {
    List<List<int>> spans(List<_Span> list) => <List<int>>[
          for (final _Span s in list)
            <int>[s.start, s.end, if (s.twilight) 1 else 0],
        ];
    if (cause != null) return <String, Object?>{'cause': cause!.name};
    if (_projection != null) return <String, Object?>{'projected': true};
    return <String, Object?>{
      'cloudMissing': _cloudMissing,
      'clear': <String, Object?>{
        'strong': spans(_clear!.strong),
        'usable': spans(_clear!.usable)
      },
      'forecast': <String, Object?>{
        'strong': spans(_forecast!.strong),
        'usable': spans(_forecast!.usable)
      },
    };
  }
}

/// Scores [input] at [reference] in one step, for callers that need no reuse across references.
CatalogueVisibility scoreCatalogueVisibility(
        CatalogueVisibilityInput input, DateTime reference) =>
    CatalogueVisibilityClassification.classify(input).at(reference);
