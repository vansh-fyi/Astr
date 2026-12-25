import '../catalog/data/services/satellite_observing.dart';
import '../catalog/domain/services/i_catalogue_observing.dart';
import '../catalog/presentation/providers/iss_tracking_provider.dart';

/// An observing-site path, in local horizon coordinates. Both the overlay and
/// the scrubber use these same samples, even as the displayed sky rotates.
class IssSkyTrack {
  IssSkyTrack._(this.id, this.samples, this.peakIndex)
      : altitudes = List<double>.unmodifiable(
            samples.map((IssPositionReading p) => p.altitudeDegrees));

  final int id;
  final List<IssPositionReading> samples;
  final List<double> altitudes;
  final int peakIndex;

  bool contains(DateTime at) =>
      !at.isBefore(samples.first.instantUtc) &&
      !at.isAfter(samples.last.instantUtc);

  static IssSkyTrack? build(IssPredictionWindow window, IssTrackedPass pass) {
    final SatelliteLook? Function(DateTime)? sample = window.sample;
    if (sample == null) return null;
    final GeometricPass g = pass.pass.geometric;
    final DateTime start = g.riseUtc ?? window.fromUtc;
    final DateTime end = g.setUtc ?? window.untilUtc;
    if (!end.isAfter(start) ||
        start.isBefore(window.fromUtc) ||
        end.isAfter(window.untilUtc) ||
        g.peakUtc.isBefore(start) ||
        g.peakUtc.isAfter(end)) {
      return null;
    }
    final Duration span = end.difference(start);
    // Roughly one-second steps, bounded even for a long clipped interval.
    final int steps = span.inSeconds.clamp(1, 1200);
    final List<IssPositionReading> points = <IssPositionReading>[];
    final int peak = (steps *
            g.peakUtc.difference(start).inMicroseconds /
            span.inMicroseconds)
        .round();
    for (int i = 0; i <= steps; i++) {
      final DateTime at = start.add(
          Duration(microseconds: (span.inMicroseconds * i / steps).round()));
      final SatelliteLook? p = sample(at);
      if (p == null) return null;
      points.add(IssPositionReading(
        instantUtc: at,
        altitudeDegrees: p.altitude,
        azimuthDegrees: p.azimuth,
        rangeKm: p.rangeKm,
        solutionId: window.solutionId,
      ));
    }
    return IssSkyTrack._(
        pass.id, List<IssPositionReading>.unmodifiable(points), peak);
  }
}

/// A preview is local to the map. Never reuse a path after a change of
/// observer, orbital solution, or prediction window.
class IssSkySession {
  IssSkySession({int? passId}) : _requested = passId;

  int? _requested;
  IssTracking tracking = const IssTracking.pending();
  IssSkyTrack? _track;
  int? _index;
  bool previewUnavailable = false;

  bool get previewing => _index != null;
  int get index => _index!;
  IssSkyTrack? get track => _track;
  IssPredictionWindow? get window => switch (tracking.predictions) {
        IssAvailable<IssPredictionWindow>(:final IssPredictionWindow value) =>
          value,
        _ => null,
      };

  IssPositionReading? get position {
    if (previewing) return _track!.samples[index];
    return switch (tracking.position) {
      IssAvailable<IssPositionReading>(:final IssPositionReading value) =>
        value,
      _ => null,
    };
  }

  void update(IssTracking next) {
    if (next.key != tracking.key ||
        next.predictions is! IssAvailable<IssPredictionWindow> ||
        next.isLoading ||
        next.position is! IssAvailable<IssPositionReading>) {
      if (previewing) previewUnavailable = true;
      _track = null;
      _index = null;
    }
    tracking = next;
    if (next.isLoading || position == null) return;
    final int? requested = _requested;
    if (requested != null) {
      _requested = null;
      preview(requested);
    }
    if (!previewing) _currentPath();
  }

  void _currentPath() {
    final DateTime? at = position?.instantUtc;
    final IssPredictionWindow? w = window;
    if (w == null || at == null) {
      _track = null;
      return;
    }
    if (_track?.contains(at) ?? false) return;
    _track = null;
    for (final IssTrackedPass pass in w.passes) {
      final GeometricPass g = pass.pass.geometric;
      if (!at.isBefore(g.riseUtc ?? w.fromUtc) &&
          !at.isAfter(g.setUtc ?? w.untilUtc)) {
        _track = IssSkyTrack.build(w, pass);
        break;
      }
    }
  }

  void preview(int id) {
    final IssPredictionWindow? w = window;
    final IssTrackedPass? pass =
        w?.passes.where((IssTrackedPass p) => p.id == id).firstOrNull;
    final IssSkyTrack? path =
        w == null || pass == null ? null : IssSkyTrack.build(w, pass);
    previewUnavailable = path == null;
    if (path == null) return;
    _track = path;
    _index = path.peakIndex;
  }

  void scrub(int value) {
    final IssSkyTrack? path = _track;
    if (path == null) return;
    previewUnavailable = false;
    _index = value.clamp(0, path.samples.length - 1);
  }

  void exitPreview() {
    previewUnavailable = false;
    _index = null;
    _currentPath();
  }
}
