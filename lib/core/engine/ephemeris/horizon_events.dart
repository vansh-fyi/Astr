import 'dart:math' as math;

/// Rise and set definitions and search, on geometric topocentric altitude.
/// Event definitions follow common almanac practice
/// (docs/astronomy-replacement.md, Events and refraction).

/// Standard horizon refraction, 34 arcminutes, as in almanac rise/set times.
const double horizonRefractionDegrees = 34 / 60;

/// Mean solar semidiameter used for the Sun's standard altitude, 16 arcmin.
const double solarSemidiameterDegrees = 16 / 60;

/// Mean lunar radius, km (IAU).
const double moonRadiusKm = 1737.4;

/// Geometric centre altitude at which the Sun's upper limb meets the
/// refracted horizon: -0.8333 degrees.
const double sunEventAltitudeDegrees =
    -(horizonRefractionDegrees + solarSemidiameterDegrees);

/// Geometric centre altitude at which a point source (planet, star) rises or
/// sets: -34 arcminutes.
const double pointEventAltitudeDegrees = -horizonRefractionDegrees;

/// Geometric topocentric centre altitude at which the Moon's upper limb meets
/// the refracted horizon, for its topocentric [distanceKm].
double moonEventAltitudeDegrees(double distanceKm) {
  if (!distanceKm.isFinite || distanceKm <= moonRadiusKm) {
    throw ArgumentError.value(distanceKm, 'distanceKm');
  }
  return -(horizonRefractionDegrees +
      math.asin(moonRadiusKm / distanceKm) * 180 / math.pi);
}

/// Atmospheric refraction for display, arcminutes, from the geometric
/// altitude (Saemundsson 1986, standard 1010 hPa and 10 C). Not used for the
/// standard event altitudes above, which use the fixed 34 arcminutes.
double refractionArcminutes(double geometricAltitudeDegrees) {
  final double h = geometricAltitudeDegrees.clamp(-1.0, 90.0);
  final double r = 1.02 / math.tan((h + 10.3 / (h + 5.11)) * math.pi / 180);
  return math.max(0, r);
}

enum HorizonEventKind { rise, set }

class HorizonEvent {
  const HorizonEvent(this.kind, this.utc);

  final HorizonEventKind kind;
  final DateTime utc;
}

/// Events in a window, or why there are none: the body stays above or below
/// the event altitude throughout. Never a null that hides the difference.
sealed class HorizonEvents {
  const HorizonEvents();
}

final class EventsFound extends HorizonEvents {
  const EventsFound(this.events);

  /// In time order.
  final List<HorizonEvent> events;
}

final class AlwaysAbove extends HorizonEvents {
  const AlwaysAbove();
}

final class AlwaysBelow extends HorizonEvents {
  const AlwaysBelow();
}

enum HorizonUnresolvedCause {
  invalidSample,
  evaluationBudget,
  insufficientExclusion
}

class HorizonUnresolvedSpan {
  const HorizonUnresolvedSpan(this.startUtc, this.endUtc, this.cause);

  final DateTime startUtc;
  final DateTime endUtc;
  final HorizonUnresolvedCause cause;
}

enum HorizonSide { above, below }

class HorizonSearchReport {
  HorizonSearchReport._(List<HorizonEvent> events,
      List<HorizonUnresolvedSpan> spans, this.wholeWindowSide)
      : crossings = List<HorizonEvent>.unmodifiable(events),
        unresolvedSpans = List<HorizonUnresolvedSpan>.unmodifiable(spans);

  /// Certified crossings in chronological order, even in an incomplete window.
  final List<HorizonEvent> crossings;
  final List<HorizonUnresolvedSpan> unresolvedSpans;

  bool get isComplete => unresolvedSpans.isEmpty;

  /// Set only for a complete window with no crossings.
  final HorizonSide? wholeWindowSide;
}

class HorizonSearchIndeterminate implements Exception {
  const HorizonSearchIndeterminate(this.report);

  final HorizonSearchReport report;

  @override
  String toString() =>
      'Horizon search unresolved in ${report.unresolvedSpans.length} span(s)';
}

/// Legacy complete-window projection. An incomplete search cannot become an
/// empty set of events or a whole-window above/below claim.
HorizonEvents findHorizonEvents({
  required double Function(DateTime utc) altitudeAt,
  required double Function(DateTime utc) eventAltitude,
  required DateTime start,
  required DateTime end,
  Duration step = const Duration(minutes: 10),
  Duration precision = const Duration(milliseconds: 100),
}) {
  final HorizonSearchReport report = searchHorizonEvents(
    altitudeAt: altitudeAt,
    eventAltitude: eventAltitude,
    start: start,
    end: end,
    step: step,
    precision: precision,
  );
  if (!report.isComplete) throw HorizonSearchIndeterminate(report);
  if (report.crossings.isNotEmpty) return EventsFound(report.crossings);
  return switch (report.wholeWindowSide!) {
    HorizonSide.above => const AlwaysAbove(),
    HorizonSide.below => const AlwaysBelow(),
  };
}

/// Finds strict crossings in `[start, end)` for the supported Sun, Moon,
/// planets and fixed directions. The residual (geometric altitude less event
/// altitude, in degrees) must be continuous and within the documented rate and
/// near-horizon curvature bounds. The caller checks complete source coverage
/// before searching, including boundary samples. A root exactly at [start]
/// also needs a strict sign on the preceding side.
///
/// A rate enclosure excludes spans far from the threshold. Near the threshold,
/// curvature bounds exclude a hidden extremum or establish a unique monotone
/// bracket. A span that cannot be decided at [precision] stays unresolved.
HorizonSearchReport searchHorizonEvents({
  required double Function(DateTime utc) altitudeAt,
  required double Function(DateTime utc) eventAltitude,
  required DateTime start,
  required DateTime end,
  Duration step = const Duration(minutes: 10),
  Duration precision = const Duration(milliseconds: 100),
  int maxEvaluations = 4096,
}) {
  if (!start.isUtc ||
      !end.isUtc ||
      !end.isAfter(start) ||
      step <= Duration.zero ||
      precision <= Duration.zero) {
    throw ArgumentError(
        'Expected a UTC window and positive step and precision');
  }
  if (maxEvaluations < 1) {
    throw ArgumentError.value(maxEvaluations, 'maxEvaluations');
  }
  return _HorizonSearch(
    (DateTime t) => altitudeAt(t) - eventAltitude(t),
    start,
    end,
    precision,
    maxEvaluations,
  ).run(step);
}

class _HorizonSearch {
  _HorizonSearch(
      this.residual, this.start, this.end, this.precision, this.maxEvaluations);

  // Angular rate of Earth rotation plus target motion, aberration and lunar
  // threshold variation. Near the horizon the altitude projection is smooth.
  // This curvature allowance applies to residuals within 15 degrees of zero.
  static const double _maxRate = 0.006; // degrees / second
  static const double _maxCurvature = 0.000002; // degrees / second squared
  static const double _curvatureDomain = 15;
  static const Duration _invalidSampleResolution = Duration(seconds: 1);

  final double Function(DateTime utc) residual;
  final DateTime start;
  final DateTime end;
  final Duration precision;
  final int maxEvaluations;
  final Map<DateTime, double> _samples = <DateTime, double>{};
  final Map<DateTime, double> _beforeZero = <DateTime, double>{};
  final Map<DateTime, double> _afterZero = <DateTime, double>{};
  final List<HorizonEvent> _events = <HorizonEvent>[];
  final List<HorizonUnresolvedSpan> _unresolved = <HorizonUnresolvedSpan>[];
  HorizonSide? _side;

  double? _at(DateTime t) {
    if (_samples.containsKey(t)) return _samples[t];
    if (_samples.length >= maxEvaluations) return null;
    final double value = residual(t);
    _samples[t] = value;
    if (value.isFinite && value != 0) {
      _side ??= value > 0 ? HorizonSide.above : HorizonSide.below;
    }
    return value;
  }

  DateTime _midpoint(DateTime a, DateTime b) =>
      a.add(Duration(microseconds: b.difference(a).inMicroseconds ~/ 2));

  void _recordCrossing(DateTime instant, double before) =>
      _events.add(HorizonEvent(
          before < 0 ? HorizonEventKind.rise : HorizonEventKind.set, instant));

  void _mark(DateTime a, DateTime b, HorizonUnresolvedCause cause) {
    final bool joinsPrevious = _unresolved.isNotEmpty &&
        _unresolved.last.endUtc == a &&
        _unresolved.last.cause == cause;
    final DateTime startUtc =
        joinsPrevious ? _unresolved.removeLast().startUtc : a;
    _unresolved.add(HorizonUnresolvedSpan(startUtc, b, cause));
  }

  void _refine(DateTime start, DateTime end, double before) {
    DateTime lo = start;
    DateTime hi = end;
    while (hi.difference(lo) > precision) {
      final DateTime mid = _midpoint(lo, hi);
      final double? fm = _at(mid);
      if (fm == null || !fm.isFinite) {
        _mark(
            lo,
            hi,
            fm == null
                ? HorizonUnresolvedCause.evaluationBudget
                : HorizonUnresolvedCause.invalidSample);
        return;
      }
      if (fm == 0) {
        _recordCrossing(mid, before);
        return;
      }
      if ((before < 0) == (fm < 0)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    _recordCrossing(_midpoint(lo, hi), before);
  }

  void _visit(DateTime a, DateTime b, double? fa, double? fb) {
    if (fa == null || fb == null) {
      _mark(a, b, HorizonUnresolvedCause.evaluationBudget);
      return;
    }
    final Duration width = b.difference(a);
    if (!fa.isFinite || !fb.isFinite) {
      if ((!fa.isFinite && !fb.isFinite) || width <= _invalidSampleResolution) {
        _mark(a, b, HorizonUnresolvedCause.invalidSample);
        return;
      }
    } else {
      final double seconds = width.inMicroseconds / 1e6;
      final double travel = _maxRate * seconds / 2;
      final bool canUseCurvature =
          math.max(fa.abs(), fb.abs()) + travel <= _curvatureDomain;
      final double chordError =
          canUseCurvature ? _maxCurvature * seconds * seconds / 8 : travel;
      if (math.min(fa, fb) > chordError || math.max(fa, fb) < -chordError) {
        return;
      }
      // A bound on the variation of the derivative around the secant.
      if (canUseCurvature &&
          (fb - fa).abs() > _maxCurvature * seconds * seconds / 2) {
        if (fa == 0) {
          _afterZero[a] = fb;
        } else if (fb == 0) {
          _beforeZero[b] = fa;
        } else if ((fa < 0) != (fb < 0)) {
          _refine(a, b, fa);
        }
        return;
      }
      if (width <= precision) {
        _mark(a, b, HorizonUnresolvedCause.insufficientExclusion);
        return;
      }
    }
    final DateTime mid = _midpoint(a, b);
    final double? fm = _at(mid);
    _visit(a, mid, fa, fm);
    _visit(mid, b, fm, fb);
  }

  HorizonSearchReport run(Duration step) {
    DateTime a = start;
    double? fa = _at(a);
    while (a.isBefore(end)) {
      final DateTime b = end.difference(a) > step ? a.add(step) : end;
      final double? fb = _at(b);
      if (fb == null) {
        _mark(a, end, HorizonUnresolvedCause.evaluationBudget);
        break;
      }
      _visit(a, b, fa, fb);
      a = b;
      fa = fb;
    }
    for (final MapEntry<DateTime, double> after in _afterZero.entries) {
      final DateTime zero = after.key;
      final double? before =
          zero == start ? _at(start.subtract(precision)) : _beforeZero[zero];
      if (before != null &&
          before.isFinite &&
          before != 0 &&
          (before < 0) != (after.value < 0)) {
        _recordCrossing(zero, before);
      } else if (zero == start &&
          (before == null || !before.isFinite || before == 0)) {
        _unresolved.add(HorizonUnresolvedSpan(
          start,
          end.difference(start) < precision ? end : start.add(precision),
          before == null
              ? HorizonUnresolvedCause.evaluationBudget
              : before.isFinite
                  ? HorizonUnresolvedCause.insufficientExclusion
                  : HorizonUnresolvedCause.invalidSample,
        ));
      }
    }
    _events.sort((HorizonEvent a, HorizonEvent b) => a.utc.compareTo(b.utc));
    _unresolved.sort((HorizonUnresolvedSpan a, HorizonUnresolvedSpan b) =>
        a.startUtc.compareTo(b.startUtc));
    return HorizonSearchReport._(_events, _unresolved,
        _events.isEmpty && _unresolved.isEmpty ? _side : null);
  }
}
