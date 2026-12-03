import '../../../core/engine/ephemeris/ephemeris_time.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../domain/entities/astronomy_observer_site.dart';
import '../domain/entities/astronomy_outcome.dart';

const Duration _lastRepresentableInstant = Duration(microseconds: 1);

typedef JplEventWindow = ({
  DateTime startUtc,
  DateTime endUtc,
  AstronomyCoverageLimit? limit,
});

/// Operation limits from the Phase 11 position and event qualification ledgers.
/// UTC–TAI verification, Earth rotation and SPK segment containment are
/// independent. UTC acts as the UT1 input only inside the qualified range.
class JplOperationCoverage {
  const JplOperationCoverage({DateTime? rotationEndUtc}) : _rotationEndUtc = rotationEndUtc;

  static final DateTime _utcTaiStart = DateTime.utc(1972);
  static final DateTime rotationStartUtc = DateTime.utc(2000);
  static final DateTime rotationEndUtc = DateTime.utc(2027, 2, 27);
  final DateTime? _rotationEndUtc;

  DateTime get _effectiveRotationEnd => _earlier(rotationEndUtc, _rotationEndUtc ?? rotationEndUtc);

  static const double _groundMinMetres = -600;
  static const double _groundMaxMetres = 10000;

  /// One light-day exceeds the observer-to-target range of every active
  /// DE442s target, including Pluto. Reserve it for the target's emission
  /// chain while the Earth reception chain only needs the requested time.
  static const double _maximumLightTimeSeconds = 86400;

  AstronomyHeight? effectiveHeight(AstronomyObserverSite site) {
    final VerifiedEllipsoidalHeight? verified = site.verifiedHeight;
    if (verified == null) {
      return site.isGroundSite ? const AssumedEllipsoidalHeight() : null;
    }
    final double metres = verified.metres;
    return metres.isFinite &&
            metres >= _groundMinMetres &&
            metres <= _groundMaxMetres &&
            verified.source.trim().isNotEmpty
        ? verified
        : null;
  }

  AstronomyCoverageLimit? topocentricTimeLimit(DateTime utc) {
    if (utc.isBefore(_utcTaiStart) || !utc.isBefore(LeapSeconds.verifiedUntil)) {
      return AstronomyCoverageLimit.utcTai;
    }
    if (utc.isBefore(rotationStartUtc) || !utc.isBefore(_effectiveRotationEnd)) {
      return AstronomyCoverageLimit.earthRotation;
    }
    return null;
  }

  /// The returned end is safe to sample. At an exclusive validity cutoff the
  /// search stops a microsecond early and the full-day claim stays incomplete.
  JplEventWindow qualifiedTimeWindow(DateTime startUtc, DateTime endUtc) => (
        startUtc: _later(startUtc, _later(rotationStartUtc, _utcTaiStart)),
        endUtc: _earlier(
            endUtc, _earlier(_effectiveRotationEnd, LeapSeconds.verifiedUntil).subtract(_lastRepresentableInstant)),
        limit: topocentricTimeLimit(startUtc) ?? topocentricTimeLimit(endUtc),
      );

  /// Intersect reception and retarded-emission coverage over the entire
  /// window. The pinned release has a single type-2 segment for each chain
  /// member. A missing or ambiguous chain fails closed.
  JplEventWindow qualifiedKernelWindow(
    SpkType2 kernel,
    int targetNaifId,
    JplEventWindow window,
  ) {
    final List<Map<String, Object>> inventory = kernel.inventory;
    final (double, double)? earth = _chainBounds(inventory, 399);
    final (double, double)? target = _chainBounds(inventory, targetNaifId);
    if (earth == null || target == null) {
      return (
        startUtc: window.startUtc,
        endUtc: window.startUtc,
        limit: AstronomyCoverageLimit.kernel,
      );
    }
    final double emissionSafeStart = target.$1 + _maximumLightTimeSeconds;
    final double startTdb = earth.$1 > emissionSafeStart ? earth.$1 : emissionSafeStart;
    final double endTdb = earth.$2 < target.$2 ? earth.$2 : target.$2;
    final DateTime start = window.startUtc;
    final DateTime end = window.endUtc;
    if (_tdb(end) < startTdb || _tdb(start) > endTdb || startTdb > endTdb) {
      return (startUtc: start, endUtc: start, limit: AstronomyCoverageLimit.kernel);
    }
    final DateTime qualifiedStart =
        _tdb(start) < startTdb ? _firstMatchingInstant(start, end, (DateTime at) => _tdb(at) >= startTdb) : start;
    final DateTime qualifiedEnd = _tdb(end) > endTdb
        ? _firstMatchingInstant(qualifiedStart, end, (DateTime at) => _tdb(at) > endTdb)
            .subtract(_lastRepresentableInstant)
        : end;
    return (
      startUtc: qualifiedStart,
      endUtc: qualifiedEnd,
      limit: qualifiedStart == start && qualifiedEnd == end ? window.limit : AstronomyCoverageLimit.kernel,
    );
  }

  static (double, double)? _chainBounds(List<Map<String, Object>> inventory, int naifId) {
    double start = double.negativeInfinity;
    double end = double.infinity;
    final Set<int> visited = <int>{};
    int body = naifId;
    while (body != 0) {
      if (!visited.add(body)) return null;
      final List<Map<String, Object>> candidates =
          inventory.where((Map<String, Object> segment) => segment['target'] == body).toList();
      if (candidates.length != 1) return null;
      final Map<String, Object> segment = candidates.single;
      final double segmentStart = segment['startTdbSeconds']! as double;
      final double segmentEnd = segment['endTdbSeconds']! as double;
      if (segmentStart > start) start = segmentStart;
      if (segmentEnd < end) end = segmentEnd;
      body = segment['centre']! as int;
    }
    return start <= end ? (start, end) : null;
  }

  static double _tdb(DateTime utc) => EphemerisTime.utcToTdbSeconds(utc, LeapSeconds.at(utc).offset);

  static DateTime _firstMatchingInstant(DateTime start, DateTime end, bool Function(DateTime) matches) {
    int low = start.microsecondsSinceEpoch;
    int high = end.microsecondsSinceEpoch;
    while (low < high) {
      final int middle = low + (high - low) ~/ 2;
      if (matches(DateTime.fromMicrosecondsSinceEpoch(middle, isUtc: true))) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return DateTime.fromMicrosecondsSinceEpoch(low, isUtc: true);
  }

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
}
