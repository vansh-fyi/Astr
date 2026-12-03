import 'astronomy_observer_site.dart';

enum AstronomyCoverageLimit { utcTai, earthRotation, kernel }

enum AstronomyFailureKind { invalidInput, kernelLoad, calculation }

sealed class AstronomyOutcome<T> {
  const AstronomyOutcome();
}

final class AstronomyComputed<T> extends AstronomyOutcome<T> {
  const AstronomyComputed(this.value, this.provenance);

  final T value;
  final AstronomyProvenance provenance;
}

final class AstronomyDateUnsupported<T> extends AstronomyOutcome<T> {
  const AstronomyDateUnsupported(this.limit);

  final AstronomyCoverageLimit limit;
}

final class AstronomyVerifiedHeightRequired<T> extends AstronomyOutcome<T> {
  const AstronomyVerifiedHeightRequired();
}

final class AstronomyFailure<T> extends AstronomyOutcome<T> {
  const AstronomyFailure(this.kind, {required this.recoverable, this.cause});

  final AstronomyFailureKind kind;
  final bool recoverable;
  final Object? cause;
}

enum AstronomyTargetIdentity { bodyCentre, systemBarycentre, fixedDirection }

/// Scientific inputs that determine this computation. Null geometric inputs
/// are reserved for site-independent operations.
class AstronomyProvenance {
  const AstronomyProvenance({
    required this.kernelSha256,
    required this.timeSource,
    required this.frame,
    required this.targetIdentity,
    this.targetNaifId,
    this.site,
    this.height,
    this.earthRotation,
  });

  final String kernelSha256;
  final String timeSource;
  final String frame;
  final AstronomyTargetIdentity targetIdentity;
  final int? targetNaifId;
  final AstronomyObserverSite? site;
  final AstronomyHeight? height;
  final String? earthRotation;
}

enum AstronomyCrossingKind { rise, set }

class AstronomyCrossing {
  const AstronomyCrossing(this.kind, this.utc);

  final AstronomyCrossingKind kind;
  final DateTime utc;
}

enum AstronomyHorizonState { alwaysAbove, alwaysBelow }

enum AstronomyEventUncertainty {
  incompleteCoverage,
  invalidSample,
  evaluationBudget,
  insufficientExclusion,
  modelSensitivity,
}

sealed class AstronomyEventSlot {
  const AstronomyEventSlot();
}

final class AstronomyEventCrossings extends AstronomyEventSlot {
  AstronomyEventCrossings(Iterable<AstronomyCrossing> crossings)
      : crossings = List<AstronomyCrossing>.unmodifiable(crossings);

  final List<AstronomyCrossing> crossings;
}

final class AstronomyEventAbsent extends AstronomyEventSlot {
  const AstronomyEventAbsent();
}

final class AstronomyEventIndeterminate extends AstronomyEventSlot {
  const AstronomyEventIndeterminate(
    this.cause, {
    this.coverageLimit,
    this.recoverable = false,
  });

  final AstronomyEventUncertainty cause;
  final AstronomyCoverageLimit? coverageLimit;
  final bool recoverable;
}

class DailyAstronomyEvents {
  DailyAstronomyEvents({
    required this.startUtc,
    required this.endUtc,
    required Iterable<AstronomyCrossing> crossings,
    required this.rise,
    required this.set,
    this.limitation,
    this.wholeDayState,
    this.peakAltitudeUtc,
  }) : crossings = List<AstronomyCrossing>.unmodifiable(crossings);

  final DateTime startUtc;
  final DateTime endUtc;
  final List<AstronomyCrossing> crossings;
  final AstronomyEventSlot rise;
  final AstronomyEventSlot set;
  final AstronomyEventIndeterminate? limitation;
  bool get isComplete => limitation == null;
  final AstronomyHorizonState? wholeDayState;

  /// Refined daily maximum of geometric altitude when found inside the day.
  final DateTime? peakAltitudeUtc;
}

typedef AstronomyAltitudeSample = ({DateTime utc, double altitudeDegrees});

/// Geometric altitude sampled across one fully supported interval. Samples
/// fall every [step] from [startUtc], and the last one is exactly [endUtc].
/// The curve is never shortened or partly filled.
class AstronomyTrajectory {
  AstronomyTrajectory({
    required this.startUtc,
    required this.endUtc,
    required this.step,
    required Iterable<AstronomyAltitudeSample> samples,
  }) : samples = List<AstronomyAltitudeSample>.unmodifiable(samples);

  final DateTime startUtc;
  final DateTime endUtc;
  final Duration step;
  final List<AstronomyAltitudeSample> samples;
}
