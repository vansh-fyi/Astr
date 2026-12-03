import 'dart:math' as math;

import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/horizon_events.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/light_time.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
import '../../catalog/domain/entities/graph_point.dart';
import '../domain/entities/astronomy_observer_site.dart';
import '../domain/entities/astronomy_outcome.dart';
import '../domain/entities/celestial_body.dart';
import '../domain/entities/observing_night.dart';
import '../domain/logic/observing_night_logic.dart';
import '../domain/services/i_observing_ephemeris.dart';
import 'jpl_operation_coverage.dart';

/// Observing operations on the bundled JPL DE442s kernel and Astr's validated
/// chain (docs/astronomy-replacement.md): IAU 2006/2000B Earth orientation,
/// topocentric light time and aberration, standard event altitudes.
///
/// Daily events use the qualified UTC-as-UT1 and WGS84 ground-height policy.
/// Mars through Pluto refer to their approved system barycentres.
class JplObservingEphemeris implements IObservingEphemeris, IQualifiedObservingEphemeris {
  JplObservingEphemeris({
    Future<SpkType2> Function()? loadKernel,
    JplOperationCoverage coverage = const JplOperationCoverage(),
    HorizontalPosition Function(TopocentricFrame, int)? evaluateBody,
  })  : _loadKernel = loadKernel ?? BundledKernel.shared,
        _coverage = coverage,
        _evaluateBody = evaluateBody ?? _body;

  final Future<SpkType2> Function() _loadKernel;
  final JplOperationCoverage _coverage;
  final HorizontalPosition Function(TopocentricFrame, int) _evaluateBody;
  Future<SpkType2>? _kernel;

  static const double _wgs84Radius = 6378.137;
  static const double _wgs84Flattening = 1 / 298.257223563;
  static const Duration _sample = Duration(minutes: 15);
  static HorizontalPosition _body(TopocentricFrame frame, int id) => frame.body(id);

  /// NAIF ids; Mars to Pluto are system barycentres.
  static int naifId(CelestialBody body) => switch (body) {
        CelestialBody.sun => 10,
        CelestialBody.moon => 301,
        CelestialBody.mercury => 199,
        CelestialBody.venus => 299,
        CelestialBody.mars => 4,
        CelestialBody.jupiter => 5,
        CelestialBody.saturn => 6,
        CelestialBody.uranus => 7,
        CelestialBody.neptune => 8,
        CelestialBody.pluto => 9,
      };

  @override
  Future<void> init() async {
    await _ready;
  }

  Future<SpkType2> get _ready => _kernel ??= _load();

  Future<SpkType2> _load() async {
    // Future.sync also makes synchronously thrown loader failures retryable.
    try {
      return await Future<SpkType2>.sync(_loadKernel);
    } catch (_) {
      _kernel = null;
      rethrow;
    }
  }

  static ObservingSite _site(double lat, double long, [double height = 0]) => ObservingSite(
        latitudeDegrees: lat,
        longitudeDegrees: long,
        ellipsoidHeightMetres: height,
        equatorialRadiusKm: _wgs84Radius,
        flattening: _wgs84Flattening,
      );

  static TopocentricFrame _frame(SpkType2 kernel, DateTime instant, double lat, double long, [double height = 0]) {
    final DateTime utc = instant.toUtc();
    return TopocentricFrame(
      kernel: kernel,
      utc: utc,
      utcTaiOffset: LeapSeconds.at(utc).offset,
      ut1MinusUtcSeconds: 0,
      site: _site(lat, long, height),
    );
  }

  static double _eventAltitude(int target, HorizontalPosition p) => switch (target) {
        10 => sunEventAltitudeDegrees,
        301 => moonEventAltitudeDegrees(p.distanceKm),
        _ => pointEventAltitudeDegrees,
      };

  static tz.Location _zone(double lat, double long) => tz.getLocation(tzmap.latLngToTimezoneString(lat, long));

  List<GraphPoint> _samples(DateTime start, Duration duration, double Function(DateTime) value) {
    final List<GraphPoint> points = <GraphPoint>[];
    for (Duration t = Duration.zero; t <= duration; t += _sample) {
      final DateTime at = start.add(t);
      points.add(GraphPoint(time: at, value: value(at)));
    }
    return points;
  }

  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    final int id = naifId(body);
    return _samples(startTime, duration, (DateTime t) => _frame(kernel, t, lat, long).body(id).altitudeDegrees);
  }

  @override
  Future<List<GraphPoint>> calculateFixedObjectTrajectory({
    required double ra,
    required double dec,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    return _samples(startTime, duration, (DateTime t) => _frame(kernel, t, lat, long).direction(ra, dec).$1);
  }

  @override
  Future<List<GraphPoint>> calculateMoonTrajectory({
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    return _samples(startTime, duration, (DateTime t) {
      final double altitude = _frame(kernel, t, lat, long).body(301).altitudeDegrees;
      return altitude > 0 ? altitude * _illumination(kernel, t) : 0;
    });
  }

  @override
  Future<double> getMoonPhase(DateTime time) async => _illumination(await _ready, time);

  /// Illuminated fraction of the Moon's disc from the Sun-Moon-Earth phase
  /// angle (geocentric, light-time corrected): (1 + cos i) / 2.
  static double _illumination(SpkType2 kernel, DateTime time) {
    final DateTime utc = time.toUtc();
    final double tdb = TopocentricFrame(
      kernel: kernel,
      utc: utc,
      utcTaiOffset: LeapSeconds.at(utc).offset,
      ut1MinusUtcSeconds: 0,
      site: _site(0, 0),
    ).tdb;
    final List<double> moon =
        lightTimeCorrectedPosition(kernel: kernel, target: 301, observer: 399, receptionTdbSeconds: tdb).j2000Km;
    final List<double> sun =
        lightTimeCorrectedPosition(kernel: kernel, target: 10, observer: 399, receptionTdbSeconds: tdb).j2000Km;
    final List<double> toEarth = <double>[-moon[0], -moon[1], -moon[2]];
    final List<double> toSun = <double>[sun[0] - moon[0], sun[1] - moon[1], sun[2] - moon[2]];
    double norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    final double cosI =
        (toEarth[0] * toSun[0] + toEarth[1] * toSun[1] + toEarth[2] * toSun[2]) / (norm(toEarth) * norm(toSun));
    return (1 + cosI.clamp(-1.0, 1.0)) / 2;
  }

  /// Standard rise/set on the observer-local civil day of [instant].
  ///
  /// Each crossing is tested within the qualified uncertainty envelope.
  /// Complete eligible coverage is required for an absence or whole-day claim.
  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (!site.hasValidCoordinates) {
      return const AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.invalidInput,
        recoverable: false,
      );
    }
    final tz.Location zone;
    try {
      zone = tz.getLocation(site.timeZoneId);
    } on tz.LocationNotFoundException catch (error) {
      return AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.invalidInput,
        recoverable: false,
        cause: error,
      );
    }
    final tz.TZDateTime local = tz.TZDateTime.from(instant, zone);
    final DateTime startUtc = tz.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    final DateTime endUtc = tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc();
    final JplEventWindow timeWindow = _coverage.qualifiedTimeWindow(startUtc, endUtc);
    if (!timeWindow.startUtc.isBefore(timeWindow.endUtc)) {
      return AstronomyDateUnsupported<DailyAstronomyEvents>(timeWindow.limit!);
    }
    final AstronomyHeight? height = _coverage.effectiveHeight(site);
    if (height == null) {
      if (site.verifiedHeight == null) return const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>();
      return AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.invalidInput,
        recoverable: false,
        cause: ArgumentError('The WGS84 height or its source is outside the qualified domain'),
      );
    }
    final SpkType2 kernel;
    try {
      kernel = await _ready;
    } catch (error) {
      return AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.kernelLoad,
        recoverable: error is! FormatException && error is! UnsupportedError,
        cause: error,
      );
    }
    final int id = naifId(body);
    final JplEventWindow window = _coverage.qualifiedKernelWindow(kernel, id, timeWindow);
    if (!window.startUtc.isBefore(window.endUtc)) {
      return AstronomyDateUnsupported<DailyAstronomyEvents>(window.limit!);
    }
    final Map<DateTime, HorizontalPosition?> samples = <DateTime, HorizontalPosition?>{};
    Object? calculationError;
    HorizontalPosition? at(DateTime utc) => samples.putIfAbsent(utc, () {
          if (_coverage.topocentricTimeLimit(utc) != null) return null;
          if (utc.isBefore(window.startUtc)) {
            final JplEventWindow preceding = _coverage.qualifiedKernelWindow(
              kernel,
              id,
              (startUtc: utc, endUtc: window.startUtc, limit: null),
            );
            if (preceding.limit != null) return null;
          }
          try {
            final HorizontalPosition position =
                _evaluateBody(_frame(kernel, utc, site.latitudeDegrees, site.longitudeDegrees, height.metres), id);
            return position.altitudeDegrees.isFinite && _eventAltitude(id, position).isFinite ? position : null;
          } catch (error) {
            calculationError ??= error;
            return null;
          }
        });
    double residual(DateTime utc) {
      final HorizontalPosition? position = at(utc);
      return position == null ? double.nan : position.altitudeDegrees - _eventAltitude(id, position);
    }

    final _QualifiedDailySearch search = _QualifiedDailySearch.search(window, residual);
    if (!samples.values.any((HorizontalPosition? position) => position != null)) {
      return AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.calculation,
        recoverable: false,
        cause: calculationError,
      );
    }
    final DailyAstronomyEvents result = search.toDailyEvents(
      startUtc: startUtc,
      endUtc: endUtc,
      coverageLimit: window.limit,
      peakAltitudeUtc: search.isComplete && window.limit == null
          ? _peakAltitude((DateTime utc) => at(utc)?.altitudeDegrees ?? double.nan, startUtc, endUtc)
          : null,
    );
    return AstronomyComputed<DailyAstronomyEvents>(
      result,
      AstronomyProvenance(
        kernelSha256: BundledKernel.sha256,
        timeSource: LeapSeconds.source,
        frame: 'DE442s J2000 treated as GCRS; geometric WGS84 topocentric with reception light time and aberration',
        targetIdentity:
            id >= 4 && id <= 9 ? AstronomyTargetIdentity.systemBarycentre : AstronomyTargetIdentity.bodyCentre,
        targetNaifId: id,
        site: site,
        height: height,
        earthRotation: 'UT1 = UTC, IAU 2006/2000B, no polar motion',
      ),
    );
  }

  /// Compatibility projection for consumers awaiting migration. The historical
  /// transit key named the daily geometric altitude peak, not meridian transit.
  @override
  Future<Map<String, DateTime?>> calculateRiseSetTransit({
    required CelestialBody body,
    String? starName,
    required DateTime date,
    required double lat,
    required double long,
  }) async {
    final tz.Location zone = _zone(lat, long);
    final AstronomyOutcome<DailyAstronomyEvents> outcome = await dailyEvents(
      body: body,
      instant: date,
      site: AstronomyObserverSite(latitudeDegrees: lat, longitudeDegrees: long, timeZoneId: zone.name),
    );
    if (outcome case AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value) when value.isComplete) {
      DateTime? first(AstronomyEventSlot slot) => switch (slot) {
            AstronomyEventCrossings(:final List<AstronomyCrossing> crossings) => crossings.first.utc,
            _ => null,
          };
      DateTime? toLocal(DateTime? t) => t == null ? null : tz.TZDateTime.from(t, zone);
      return <String, DateTime?>{
        'rise': toLocal(first(value.rise)),
        'set': toLocal(first(value.set)),
        'transit': toLocal(value.peakAltitudeUtc),
      };
    }
    throw StateError('Daily events are incomplete or unavailable');
  }

  /// Highest point in the window, refined by golden-section search around the
  /// highest 10-minute sample. Null when the highest point is at an edge.
  static DateTime? _peakAltitude(double Function(DateTime) altitude, DateTime start, DateTime end) {
    const Duration step = Duration(minutes: 10);
    DateTime best = start;
    double bestAlt = altitude(start);
    if (!bestAlt.isFinite) return null;
    for (DateTime t = start.add(step); !t.isAfter(end); t = t.add(step)) {
      final double a = altitude(t);
      if (!a.isFinite) return null;
      if (a > bestAlt) {
        best = t;
        bestAlt = a;
      }
    }
    if (best == start || !best.add(step).isBefore(end)) return null;
    double lo = best.subtract(step).microsecondsSinceEpoch.toDouble();
    double hi = best.add(step).microsecondsSinceEpoch.toDouble();
    const double ratio = 0.6180339887498949;
    DateTime time(double us) => DateTime.fromMicrosecondsSinceEpoch(us.round(), isUtc: true);
    while (hi - lo > 1e6) {
      final double m1 = hi - ratio * (hi - lo);
      final double m2 = lo + ratio * (hi - lo);
      final double a = altitude(time(m1));
      final double b = altitude(time(m2));
      if (!a.isFinite || !b.isFinite) return null;
      if (a < b) {
        lo = m1;
      } else {
        hi = m2;
      }
    }
    return time((lo + hi) / 2);
  }

  @override
  Future<ObservingNight> getObservingNight({
    required DateTime instant,
    required double lat,
    required double long,
  }) async {
    final SpkType2 kernel = await _ready;
    return observingNightAt(
      zone: _zone(lat, long),
      instant: instant,
      sunAltitude: (DateTime t) => _frame(kernel, t, lat, long).body(10).altitudeDegrees,
    );
  }

  @override
  Future<ObservingNight> observingNightFor({
    required DateTime civilDate,
    required double lat,
    required double long,
  }) async {
    final SpkType2 kernel = await _ready;
    return observingNightFrom(
      zone: _zone(lat, long),
      civilDate: civilDate,
      sunAltitude: (DateTime t) => _frame(kernel, t, lat, long).body(10).altitudeDegrees,
    );
  }
}

/// The numerical search isolates candidate roots in the nominal model and in
/// both edges of the qualified residual envelope. A crossing can survive an
/// unrelated failed span or a different region with unstable topology.
class _QualifiedDailySearch {
  const _QualifiedDailySearch(this.crossings, this.side, this.uncertainty);

  factory _QualifiedDailySearch.search(JplEventWindow window, double Function(DateTime) residual) {
    HorizonSearchReport search(double threshold) => searchHorizonEvents(
          altitudeAt: residual,
          eventAltitude: (_) => threshold,
          start: window.startUtc,
          end: window.endUtc,
        );
    final HorizonSearchReport nominal = search(0);
    final HorizonSearchReport positive = search(_residualAllowance);
    final HorizonSearchReport negative = search(-_residualAllowance);
    final List<HorizonSearchReport> reports = <HorizonSearchReport>[nominal, positive, negative];
    final List<AstronomyCrossing> certified = <AstronomyCrossing>[];
    for (final HorizonEvent candidate in nominal.crossings) {
      final DateTime? a = _matchingRoot(positive, candidate);
      final DateTime? b = _matchingRoot(negative, candidate);
      if (a == null || b == null) continue;
      final DateTime left = (a.isBefore(b) ? a : b).subtract(_rootPrecision);
      final DateTime right = (a.isBefore(b) ? b : a).add(_rootPrecision);
      if (!left.isAfter(window.startUtc) ||
          !right.isBefore(window.endUtc) ||
          !candidate.utc.isAfter(left) ||
          !candidate.utc.isBefore(right) ||
          reports.any((HorizonSearchReport report) => report.unresolvedSpans.any(
                (HorizonUnresolvedSpan span) => span.startUtc.isBefore(right) && span.endUtc.isAfter(left),
              ))) {
        continue;
      }
      final double width = right.difference(left).inMicroseconds / Duration.microsecondsPerSecond;
      final double leftResidual = residual(left);
      final double rightResidual = residual(right);
      final double secant = (rightResidual - leftResidual) / width;
      final double derivativeBound = _curvatureBound * width / 2 + _rateAllowance;
      final bool robust = candidate.kind == HorizonEventKind.rise
          ? leftResidual < -_residualAllowance && rightResidual > _residualAllowance && secant > derivativeBound
          : leftResidual > _residualAllowance && rightResidual < -_residualAllowance && secant < -derivativeBound;
      if (robust) {
        certified.add(AstronomyCrossing(
          _crossingKind(candidate.kind),
          candidate.utc,
        ));
      }
    }
    final Set<HorizonUnresolvedCause> causes = <HorizonUnresolvedCause>{
      for (final HorizonSearchReport report in reports)
        for (final HorizonUnresolvedSpan span in report.unresolvedSpans) span.cause,
    };
    final bool sameTopology = reports.every(
      (HorizonSearchReport report) {
        if (report.crossings.length != certified.length || report.wholeWindowSide != nominal.wholeWindowSide) {
          return false;
        }
        return Iterable<int>.generate(certified.length).every(
          (int i) =>
              _crossingKind(report.crossings[i].kind) == certified[i].kind &&
              report.crossings[i].utc.difference(certified[i].utc).abs() <= _timingAllowance - _rootPrecision,
        );
      },
    );
    final AstronomyEventUncertainty? uncertainty = switch (causes) {
      _ when causes.contains(HorizonUnresolvedCause.invalidSample) => AstronomyEventUncertainty.invalidSample,
      _ when causes.contains(HorizonUnresolvedCause.evaluationBudget) => AstronomyEventUncertainty.evaluationBudget,
      _ when causes.contains(HorizonUnresolvedCause.insufficientExclusion) =>
        AstronomyEventUncertainty.insufficientExclusion,
      _ when !sameTopology => AstronomyEventUncertainty.modelSensitivity,
      _ => null,
    };
    return _QualifiedDailySearch(certified, nominal.wholeWindowSide, uncertainty);
  }

  static const double _residualAllowance = 25 / 3600;
  static const double _rateAllowance = 0.00002;
  static const double _curvatureBound = 0.000002;
  static const Duration _timingAllowance = Duration(seconds: 30);
  static const Duration _rootPrecision = Duration(milliseconds: 100);

  final List<AstronomyCrossing> crossings;
  final HorizonSide? side;
  final AstronomyEventUncertainty? uncertainty;

  bool get isComplete => uncertainty == null;

  static AstronomyCrossingKind _crossingKind(HorizonEventKind kind) => switch (kind) {
        HorizonEventKind.rise => AstronomyCrossingKind.rise,
        HorizonEventKind.set => AstronomyCrossingKind.set,
      };

  static DateTime? _matchingRoot(HorizonSearchReport report, HorizonEvent nominal) {
    final Iterable<HorizonEvent> matches = report.crossings.where(
      (HorizonEvent event) =>
          event.kind == nominal.kind && event.utc.difference(nominal.utc).abs() <= _timingAllowance - _rootPrecision,
    );
    return matches.length == 1 ? matches.single.utc : null;
  }

  DailyAstronomyEvents toDailyEvents({
    required DateTime startUtc,
    required DateTime endUtc,
    required AstronomyCoverageLimit? coverageLimit,
    required DateTime? peakAltitudeUtc,
  }) {
    final AstronomyEventIndeterminate? limitation = coverageLimit != null
        ? AstronomyEventIndeterminate(AstronomyEventUncertainty.incompleteCoverage, coverageLimit: coverageLimit)
        : uncertainty == null
            ? null
            : AstronomyEventIndeterminate(uncertainty!);
    final bool complete = limitation == null;
    AstronomyEventSlot slot(AstronomyCrossingKind kind) {
      final List<AstronomyCrossing> found = crossings.where((AstronomyCrossing event) => event.kind == kind).toList();
      if (found.isNotEmpty) return AstronomyEventCrossings(found);
      return limitation ?? const AstronomyEventAbsent();
    }

    return DailyAstronomyEvents(
      startUtc: startUtc,
      endUtc: endUtc,
      crossings: crossings,
      rise: slot(AstronomyCrossingKind.rise),
      set: slot(AstronomyCrossingKind.set),
      limitation: limitation,
      wholeDayState: complete
          ? switch (side) {
              HorizonSide.above => AstronomyHorizonState.alwaysAbove,
              HorizonSide.below => AstronomyHorizonState.alwaysBelow,
              null => null,
            }
          : null,
      peakAltitudeUtc: peakAltitudeUtc,
    );
  }
}
