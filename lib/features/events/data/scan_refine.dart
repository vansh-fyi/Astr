/// Scan a quantity over a span, bracket each place it crosses a target and
/// refine the crossing (or an extremum) to well under a second.
///
/// Every event finder (Moon phases, seasons, oppositions, elongations) reuses
/// this one helper. Every call is bounded: a scan longer than `maxSteps` is
/// rejected rather than run, every refinement ends within `maxIterations`, and
/// a non-finite value ends the search with a typed [ScanFailure] instead of a
/// wrong answer. A span with no crossing returns an empty list, never a guess.
library;

import 'package:fpdart/fpdart.dart';

/// The most samples one [findRoots] call may take (the scan's maximum length).
const int defaultMaxScanSteps = 5000;

/// The most iterations one [refineRoot] or [refineExtremum] call may take.
const int defaultMaxIterations = 100;

/// Why a scan or refinement stopped without an answer.
enum ScanFailureKind {
  /// The quantity returned NaN or an infinity.
  nonFinite,

  /// The span would need more than `maxSteps` samples.
  spanTooLong,

  /// The span is empty or reversed, or the step is not positive.
  invalidSpan,

  /// The two ends of a bracket do not straddle the target.
  notBracketed,

  /// The iteration cap ended the search before the tolerance was met.
  iterationLimit,
}

/// A typed reason a scan or refinement produced no answer.
class ScanFailure {
  const ScanFailure(this.kind, this.message);

  final ScanFailureKind kind;
  final String message;

  @override
  String toString() => 'ScanFailure(${kind.name}: $message)';
}

/// A quantity sampled at a UTC instant.
typedef ScanQuantity = double Function(DateTime utc);

/// A sub-interval of a scan in which the quantity crosses the target once.
class RootBracket {
  const RootBracket({required this.start, required this.end, required this.increasing});

  final DateTime start;
  final DateTime end;

  /// True when the (wrapped) difference to the target goes from below to above.
  final bool increasing;
}

/// A refined extremum: the instant and the quantity there.
class Extremum {
  const Extremum({required this.time, required this.value});

  final DateTime time;
  final double value;
}

/// [degrees] folded into (-180, 180].
double wrapDegrees(double degrees) {
  double wrapped = degrees % 360;
  if (wrapped > 180) wrapped -= 360;
  if (wrapped <= -180) wrapped += 360;
  return wrapped;
}

DateTime _utc(double microseconds) => DateTime.fromMicrosecondsSinceEpoch(microseconds.round(), isUtc: true);

/// The signed distance of [value] from [target]; on the wrapped difference
/// when [wrap] is set so an angle crossing 360 -> 0 is one continuous line.
double _difference(double value, double target, bool wrap) =>
    wrap ? wrapDegrees(value - target) : value - target;

/// Zero counts as non-negative, so a crossing that lands exactly on a sample
/// belongs to exactly one bracket.
bool _negative(double difference) => difference < 0;

/// Scan [quantity] over [from] to [to] every [step] and return each
/// sub-interval whose ends fall on opposite sides of [target], in time order.
///
/// Set [wrap] for angles in degrees: the comparison is on the wrapped
/// difference, so 359 -> 1 is a continuous passage through 0 and the jump of
/// the wrapped difference at plus or minus 180 is not mistaken for a crossing.
/// For that to hold the quantity must move less than 180 degrees per [step].
///
/// Left with [ScanFailureKind.invalidSpan] for a reversed span or a
/// non-positive step, [ScanFailureKind.spanTooLong] when more than [maxSteps]
/// steps would be needed (nothing is scanned) and [ScanFailureKind.nonFinite]
/// at the first non-finite sample.
Either<ScanFailure, List<RootBracket>> findRoots({
  required ScanQuantity quantity,
  required DateTime from,
  required DateTime to,
  required Duration step,
  double target = 0,
  bool wrap = false,
  int maxSteps = defaultMaxScanSteps,
}) {
  final int fromUs = from.toUtc().microsecondsSinceEpoch;
  final int toUs = to.toUtc().microsecondsSinceEpoch;
  final int stepUs = step.inMicroseconds;
  if (stepUs <= 0 || toUs <= fromUs) {
    return const Left<ScanFailure, List<RootBracket>>(
        ScanFailure(ScanFailureKind.invalidSpan, 'The span must be forward and the step positive.'));
  }
  final int steps = ((toUs - fromUs) + stepUs - 1) ~/ stepUs;
  if (steps > maxSteps) {
    return Left<ScanFailure, List<RootBracket>>(ScanFailure(
        ScanFailureKind.spanTooLong, 'The span needs $steps steps; the limit is $maxSteps.'));
  }

  final List<RootBracket> brackets = <RootBracket>[];
  int previousUs = fromUs;
  final double previous = quantity(DateTime.fromMicrosecondsSinceEpoch(previousUs, isUtc: true));
  if (!previous.isFinite) return _nonFinite();
  double previousDifference = _difference(previous, target, wrap);
  for (int i = 1; i <= steps; i++) {
    final int currentUs = i == steps ? toUs : fromUs + i * stepUs;
    final double current = quantity(DateTime.fromMicrosecondsSinceEpoch(currentUs, isUtc: true));
    if (!current.isFinite) return _nonFinite();
    final double currentDifference = _difference(current, target, wrap);
    final bool crosses = _negative(previousDifference) != _negative(currentDifference);
    // A wrapped difference that jumps across plus or minus 180 flips sign
    // without passing through the target; a real crossing moves less than 180.
    final bool genuine = !wrap || (currentDifference - previousDifference).abs() < 180;
    if (crosses && genuine) {
      brackets.add(RootBracket(
        start: DateTime.fromMicrosecondsSinceEpoch(previousUs, isUtc: true),
        end: DateTime.fromMicrosecondsSinceEpoch(currentUs, isUtc: true),
        increasing: _negative(previousDifference),
      ));
    }
    previousUs = currentUs;
    previousDifference = currentDifference;
  }
  return Right<ScanFailure, List<RootBracket>>(brackets);
}

Left<ScanFailure, T> _nonFinite<T>() =>
    Left<ScanFailure, T>(const ScanFailure(ScanFailureKind.nonFinite, 'The quantity was not finite.'));

/// Bisect [bracket] to [toleranceSeconds] and return the instant the quantity
/// reaches [target] (on the wrapped difference when [wrap] is set).
///
/// Ends within [maxIterations]: when the tolerance is not met by then the
/// result is [ScanFailureKind.iterationLimit], never a half-refined time.
Either<ScanFailure, DateTime> refineRoot({
  required ScanQuantity quantity,
  required RootBracket bracket,
  double target = 0,
  bool wrap = false,
  double toleranceSeconds = 0.1,
  int maxIterations = defaultMaxIterations,
}) {
  double lo = bracket.start.toUtc().microsecondsSinceEpoch.toDouble();
  double hi = bracket.end.toUtc().microsecondsSinceEpoch.toDouble();
  final double toleranceUs = toleranceSeconds * 1e6;
  final double loValue = quantity(_utc(lo));
  final double hiValue = quantity(_utc(hi));
  if (!loValue.isFinite || !hiValue.isFinite) return _nonFinite();
  final bool loNegative = _negative(_difference(loValue, target, wrap));
  if (loNegative == _negative(_difference(hiValue, target, wrap))) {
    return const Left<ScanFailure, DateTime>(
        ScanFailure(ScanFailureKind.notBracketed, 'The bracket does not straddle the target.'));
  }
  for (int i = 0; i < maxIterations; i++) {
    if (hi - lo <= toleranceUs) return Right<ScanFailure, DateTime>(_utc((lo + hi) / 2));
    final double mid = (lo + hi) / 2;
    final double value = quantity(_utc(mid));
    if (!value.isFinite) return _nonFinite();
    if (_negative(_difference(value, target, wrap)) == loNegative) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  if (hi - lo <= toleranceUs) return Right<ScanFailure, DateTime>(_utc((lo + hi) / 2));
  return const Left<ScanFailure, DateTime>(
      ScanFailure(ScanFailureKind.iterationLimit, 'The iteration limit ended the search before the tolerance.'));
}

/// The maximum (or the minimum when [maximize] is false) of [quantity]
/// between [from] and [to], by golden-section search to [toleranceSeconds].
///
/// The quantity must have a single extremum in the span; scan first with
/// [findRoots] on its slope or a coarse grid to isolate it. Ends within
/// [maxIterations] and returns [ScanFailureKind.iterationLimit] otherwise.
Either<ScanFailure, Extremum> refineExtremum({
  required ScanQuantity quantity,
  required DateTime from,
  required DateTime to,
  bool maximize = true,
  double toleranceSeconds = 0.1,
  int maxIterations = defaultMaxIterations,
}) {
  double lo = from.toUtc().microsecondsSinceEpoch.toDouble();
  double hi = to.toUtc().microsecondsSinceEpoch.toDouble();
  if (hi <= lo) {
    return const Left<ScanFailure, Extremum>(
        ScanFailure(ScanFailureKind.invalidSpan, 'The span must be forward.'));
  }
  const double ratio = 0.6180339887498949;
  final double toleranceUs = toleranceSeconds * 1e6;
  for (int i = 0; i < maxIterations && hi - lo > toleranceUs; i++) {
    final double m1 = hi - ratio * (hi - lo);
    final double m2 = lo + ratio * (hi - lo);
    final double a = quantity(_utc(m1));
    final double b = quantity(_utc(m2));
    if (!a.isFinite || !b.isFinite) return _nonFinite();
    if (maximize ? a < b : a > b) {
      lo = m1;
    } else {
      hi = m2;
    }
  }
  if (hi - lo > toleranceUs) {
    return const Left<ScanFailure, Extremum>(
        ScanFailure(ScanFailureKind.iterationLimit, 'The iteration limit ended the search before the tolerance.'));
  }
  final DateTime time = _utc((lo + hi) / 2);
  final double value = quantity(time);
  if (!value.isFinite) return _nonFinite();
  return Right<ScanFailure, Extremum>(Extremum(time: time, value: value));
}
