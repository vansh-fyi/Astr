import 'package:fpdart/fpdart.dart';

import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/error/failure.dart';
import '../domain/entities/celestial_event.dart';
import '../domain/entities/event_kind.dart';
import '../domain/entities/event_type.dart';
import 'scan_refine.dart';

/// One kind of event the JPL-backed source can find, such as Moon phases or
/// the seasons.
///
/// A finder scans a quantity on the DE442s chain (`SolarSystemGeometry`) over
/// a UTC span, brackets each crossing and refines it with `scan_refine.dart`.
/// `JplEventSource` owns coverage, the kernel and the overlap rule; a finder
/// only answers "which of my events occur in this span".
abstract interface class EventFinder {
  /// The event types this finder produces. The source declares exactly the
  /// union of these as its coverage.
  Set<EventType> get types;

  /// How the events of this finder behave in time.
  EventKind get kind;

  /// The longest half-width of an event's allowed window: 12 hours for an
  /// instant with a viewing window, zero for an informational instant. The
  /// source widens the requested span by this on both sides, so an event that
  /// occurs just outside the span but whose window reaches into it is found.
  Duration get windowMargin;

  /// Every event whose occurrence lies in `[startUtc, endUtc)`, in time order.
  ///
  /// The same event has the same occurrence and id whatever span found it.
  /// Throws [EventFinderException] when a scan or refinement fails.
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc);
}

/// A scan or refinement ended without an answer. Carries the typed failure.
class EventFinderException implements Exception {
  const EventFinderException(this.failure);

  final Failure failure;

  @override
  String toString() => 'EventFinderException(${failure.message})';
}

/// The instant of an event, truncated to the second, as `20260718T195200Z`:
/// the stable part of an event id. The refined instant is the same whatever
/// span found the event (see [findCrossings]), so the id is too.
String eventIdInstant(DateTime utc) {
  final String iso = utc.toUtc().toIso8601String();
  return '${iso.substring(0, 19).replaceAll('-', '').replaceAll(':', '')}Z';
}

/// How many scan steps one slice takes before the finder yields.
const int defaultSliceSteps = 120;

/// Every instant in `[fromUtc, toUtc)` at which [quantity] (an angle in
/// degrees when [wrap] is set) crosses any of [targets], refined to
/// [toleranceSeconds], with the index of the target crossed.
///
/// Heavy scans stay on the main isolate in bounded slices: at most
/// [sliceSteps] samples run before the work awaits a zero-length delay, so
/// the event loop (the UI) gets a turn between slices.
///
/// The scan grid is anchored to the Unix epoch, not to [fromUtc]: the same
/// crossing is always found in the same bracket and refined to the same
/// instant whatever span asked for it, which is what makes an event's time and
/// id stable. [quantity] is sampled once per grid instant however many
/// [targets] there are.
///
/// Throws [EventFinderException] on a typed scan failure.
Future<List<(int, DateTime)>> findCrossings({
  required ScanQuantity quantity,
  required DateTime fromUtc,
  required DateTime toUtc,
  required Duration step,
  required List<double> targets,
  bool wrap = true,
  double toleranceSeconds = 0.5,
  int sliceSteps = defaultSliceSteps,
}) async {
  final int stepUs = step.inMicroseconds;
  final int gridStart = _floorDiv(fromUtc.toUtc().microsecondsSinceEpoch, stepUs) * stepUs;
  final int gridEnd = -_floorDiv(-toUtc.toUtc().microsecondsSinceEpoch, stepUs) * stepUs;
  if (gridEnd <= gridStart) return const <(int, DateTime)>[];

  final Map<int, double> samples = <int, double>{};
  double sampled(DateTime utc) => samples.putIfAbsent(utc.microsecondsSinceEpoch, () => quantity(utc));

  final List<(int, DateTime)> found = <(int, DateTime)>[];
  for (int sliceStart = gridStart; sliceStart < gridEnd; sliceStart += sliceSteps * stepUs) {
    final int sliceEnd = sliceStart + sliceSteps * stepUs < gridEnd ? sliceStart + sliceSteps * stepUs : gridEnd;
    final DateTime from = DateTime.fromMicrosecondsSinceEpoch(sliceStart, isUtc: true);
    final DateTime to = DateTime.fromMicrosecondsSinceEpoch(sliceEnd, isUtc: true);
    for (int i = 0; i < targets.length; i++) {
      final Either<ScanFailure, List<RootBracket>> brackets = findRoots(
        quantity: sampled,
        from: from,
        to: to,
        step: step,
        target: targets[i],
        wrap: wrap,
        maxSteps: sliceSteps,
      );
      for (final RootBracket bracket in _orThrow(brackets)) {
        final DateTime time = _orThrow(refineRoot(
          quantity: sampled,
          bracket: bracket,
          target: targets[i],
          wrap: wrap,
          toleranceSeconds: toleranceSeconds,
        ));
        if (!time.isBefore(fromUtc) && time.isBefore(toUtc)) found.add((i, time));
      }
    }
    // Samples of a finished slice are not asked for again except the shared
    // boundary one; keep memory bounded across a long span.
    samples.clear();
    // Let the event loop run between slices.
    await Future<void>.delayed(Duration.zero);
  }
  found.sort(((int, DateTime) a, (int, DateTime) b) => a.$2.compareTo(b.$2));
  return found;
}

int _floorDiv(int a, int b) {
  final int q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}

T _orThrow<T>(Either<ScanFailure, T> result) => result.fold(
      (ScanFailure failure) => throw EventFinderException(CalculationFailure(failure.message)),
      (T value) => value,
    );
