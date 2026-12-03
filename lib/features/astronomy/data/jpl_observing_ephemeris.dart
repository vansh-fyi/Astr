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

typedef _EventSample = ({double altitude, double residual});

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

  /// Every concurrent caller shares one load attempt. Only a recoverable
  /// failure of that same attempt is forgotten, so a same-key Retry loads
  /// again while a malformed or unsupported kernel is not re-read per request.
  Future<SpkType2> get _ready {
    final Future<SpkType2>? memoized = _kernel;
    if (memoized != null) return memoized;
    // Future.sync also makes synchronously thrown loader failures retryable.
    final Future<SpkType2> attempt = Future<SpkType2>.sync(_loadKernel);
    _kernel = attempt;
    attempt.then<void>((_) {}, onError: (Object error) {
      if (identical(_kernel, attempt) && _recoverableKernelError(error)) _kernel = null;
    });
    return attempt;
  }

  static bool _recoverableKernelError(Object error) => error is! FormatException && error is! UnsupportedError;

  static ObservingSite _site(double lat, double long, [double height = 0]) => ObservingSite(
        latitudeDegrees: lat,
        longitudeDegrees: long,
        ellipsoidHeightMetres: height,
        equatorialRadiusKm: _wgs84Radius,
        flattening: _wgs84Flattening,
      );

  static double _eventAltitude(int target, HorizontalPosition p) => switch (target) {
        10 => sunEventAltitudeDegrees,
        301 => moonEventAltitudeDegrees(p.distanceKm),
        _ => pointEventAltitudeDegrees,
      };

  static tz.Location _zone(double lat, double long) => tz.getLocation(tzmap.latLngToTimezoneString(lat, long));

  static AstronomyFailure<T> _invalidInput<T>([Object? cause]) =>
      AstronomyFailure<T>(AstronomyFailureKind.invalidInput, recoverable: false, cause: cause);

  static AstronomyOutcome<T> _heightFailure<T>(AstronomyObserverSite site) => site.verifiedHeight == null
      ? AstronomyVerifiedHeightRequired<T>()
      : _invalidInput<T>(ArgumentError('The WGS84 height or its source is outside the qualified domain'));

  static AstronomyFailure<T> _kernelFailure<T>(Object cause) => AstronomyFailure<T>(
        AstronomyFailureKind.kernelLoad,
        recoverable: _recoverableKernelError(cause),
        cause: cause,
      );

  static bool _validDirection(double ra, double dec) =>
      ra.isFinite && ra >= 0 && ra <= 360 && dec.isFinite && dec.abs() <= 90;

  static AstronomyObserverSite _coordinateSite(double lat, double long) => AstronomyObserverSite(
        latitudeDegrees: lat,
        longitudeDegrees: long,
        timeZoneId: lat.abs() <= 90 && long.abs() <= 180 ? _zone(lat, long).name : 'UTC',
      );

  /// Geometric altitude on the qualified site every 15 minutes from [start],
  /// with the last sample exactly at [end]. The whole plot interval must be
  /// supported, unlike daily rise and set markers, which keep partial results.
  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) {
    final int id = naifId(body);
    return _trajectory(site, start, end, id, (TopocentricFrame frame) => _evaluateBody(frame, id).altitudeDegrees);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    if (!_validDirection(ra, dec)) return _invalidInput<AstronomyTrajectory>();
    return _trajectory(site, start, end, null, (TopocentricFrame frame) => frame.direction(ra, dec).$1);
  }

  /// One unusable sample fails the whole curve with its cause. A curve is
  /// never cut short at a coverage limit or filled with assumed values.
  Future<AstronomyOutcome<AstronomyTrajectory>> _trajectory(
    AstronomyObserverSite site,
    DateTime start,
    DateTime end,
    int? targetId,
    double Function(TopocentricFrame) altitude,
  ) =>
      _withQualifiedWindow<AstronomyTrajectory>(
        site: site,
        start: start,
        end: end,
        targetId: targetId,
        compute: (SpkType2 kernel, AstronomyHeight height, JplEventWindow window) {
          final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
          for (DateTime utc = window.startUtc;; utc = utc.add(_sample)) {
            final DateTime at = utc.isBefore(window.endUtc) ? utc : window.endUtc;
            final double value = altitude(_coverage.topocentricFrame(kernel, at, site, height));
            if (!value.isFinite) {
              return AstronomyFailure<AstronomyTrajectory>(
                AstronomyFailureKind.calculation,
                recoverable: false,
                cause: StateError('Non-finite altitude at ${at.toIso8601String()}'),
              );
            }
            samples.add((utc: at, altitudeDegrees: value));
            if (at == window.endUtc) break;
          }
          return AstronomyComputed<AstronomyTrajectory>(
            AstronomyTrajectory(startUtc: window.startUtc, endUtc: window.endUtc, step: _sample, samples: samples),
            _coverage.topocentricProvenance(site, height, targetId),
          );
        },
      );

  /// Compatibility projection on the 15-minute grid from [startTime]; an
  /// off-grid final sample is left out, as before. Unavailable curves throw.
  static List<GraphPoint> _legacyCurve(
    DateTime startTime,
    AstronomyOutcome<AstronomyTrajectory> outcome, [
    double Function(AstronomyAltitudeSample)? value,
  ]) {
    final AstronomyTrajectory trajectory = _legacyValue(outcome);
    return <GraphPoint>[
      for (final AstronomyAltitudeSample sample in trajectory.samples)
        if (sample.utc.difference(trajectory.startUtc).inMicroseconds % _sample.inMicroseconds == 0)
          GraphPoint(
            time: startTime.add(sample.utc.difference(trajectory.startUtc)),
            value: value == null ? sample.altitudeDegrees : value(sample),
          ),
    ];
  }

  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async =>
      _legacyCurve(
        startTime,
        await altitudeTrajectory(
          body: body,
          start: startTime,
          end: startTime.add(duration),
          site: _coordinateSite(lat, long),
        ),
      );

  @override
  Future<List<GraphPoint>> calculateFixedObjectTrajectory({
    required double ra,
    required double dec,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async =>
      _legacyCurve(
        startTime,
        await fixedTrajectory(
          ra: ra,
          dec: dec,
          start: startTime,
          end: startTime.add(duration),
          site: _coordinateSite(lat, long),
        ),
      );

  /// The object graph's moon value: altitude times illuminated fraction while
  /// up, else 0. A stand-in kept off the typed contract until its replacement.
  @override
  Future<List<GraphPoint>> calculateMoonTrajectory({
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final AstronomyOutcome<AstronomyTrajectory> moon = await altitudeTrajectory(
      body: CelestialBody.moon,
      start: startTime,
      end: startTime.add(duration),
      site: _coordinateSite(lat, long),
    );
    final AstronomyTrajectory curve = _legacyValue(moon);
    // Already loaded for the curve. The geocentric phase also needs the Sun's
    // emission chain over the same interval.
    final SpkType2 kernel = await _ready;
    final JplEventWindow interval = (startUtc: curve.startUtc, endUtc: curve.endUtc, limit: null);
    if (_coverage.qualifiedKernelWindow(kernel, 10, interval).limit case final AstronomyCoverageLimit limit) {
      return _legacyCurve(startTime, AstronomyDateUnsupported<AstronomyTrajectory>(limit));
    }
    return _legacyCurve(
      startTime,
      moon,
      (AstronomyAltitudeSample sample) =>
          sample.altitudeDegrees > 0 ? sample.altitudeDegrees * _illumination(kernel, sample.utc) : 0,
    );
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
  }) {
    final int id = naifId(body);
    return _dailyEvents(instant, site, id, (TopocentricFrame frame) {
      final HorizontalPosition position = _evaluateBody(frame, id);
      return (altitude: position.altitudeDegrees, residual: position.altitudeDegrees - _eventAltitude(id, position));
    });
  }

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedDailyEvents({
    required double ra,
    required double dec,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (!_validDirection(ra, dec)) return _invalidInput<DailyAstronomyEvents>();
    return _dailyEvents(instant, site, null, (TopocentricFrame frame) {
      final double altitude = frame.direction(ra, dec).$1;
      return (altitude: altitude, residual: altitude - pointEventAltitudeDegrees);
    });
  }

  Future<AstronomyOutcome<DailyAstronomyEvents>> _dailyEvents(
    DateTime instant,
    AstronomyObserverSite site,
    int? targetId,
    _EventSample Function(TopocentricFrame) evaluate,
  ) async {
    if (!site.hasValidCoordinates) return _invalidInput<DailyAstronomyEvents>();
    final tz.Location zone;
    try {
      zone = tz.getLocation(site.timeZoneId);
    } on tz.LocationNotFoundException catch (error) {
      return _invalidInput<DailyAstronomyEvents>(error);
    }
    final tz.TZDateTime local = tz.TZDateTime.from(instant, zone);
    final DateTime startUtc = tz.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    final DateTime endUtc = tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc();
    final JplEventWindow timeWindow = _coverage.qualifiedTimeWindow(startUtc, endUtc);
    if (!timeWindow.startUtc.isBefore(timeWindow.endUtc)) {
      return AstronomyDateUnsupported<DailyAstronomyEvents>(timeWindow.limit!);
    }
    final AstronomyHeight? height = _coverage.effectiveHeight(site);
    if (height == null) return _heightFailure<DailyAstronomyEvents>(site);
    final SpkType2 kernel;
    try {
      kernel = await _ready;
    } catch (error) {
      return _kernelFailure<DailyAstronomyEvents>(error);
    }
    final JplEventWindow window = _coverage.qualifiedKernelWindow(kernel, targetId, timeWindow);
    if (!window.startUtc.isBefore(window.endUtc)) {
      return AstronomyDateUnsupported<DailyAstronomyEvents>(window.limit!);
    }
    final Map<DateTime, _EventSample?> samples = <DateTime, _EventSample?>{};
    Object? calculationError;
    _EventSample? at(DateTime utc) => samples.putIfAbsent(utc, () {
          if (_coverage.topocentricTimeLimit(utc) != null) return null;
          if (utc.isBefore(window.startUtc)) {
            final JplEventWindow preceding = _coverage.qualifiedKernelWindow(
              kernel,
              targetId,
              (startUtc: utc, endUtc: window.startUtc, limit: null),
            );
            if (preceding.limit != null) return null;
          }
          try {
            final _EventSample sample = evaluate(_coverage.topocentricFrame(kernel, utc, site, height));
            return sample.altitude.isFinite && sample.residual.isFinite ? sample : null;
          } catch (error) {
            calculationError ??= error;
            return null;
          }
        });
    final _QualifiedHorizonSearch search =
        _QualifiedHorizonSearch.search(window, (DateTime utc) => at(utc)?.residual ?? double.nan);
    if (!samples.values.any((_EventSample? sample) => sample != null)) {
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
          ? _peakAltitude((DateTime utc) => at(utc)?.altitude ?? double.nan, startUtc, endUtc)
          : null,
    );
    return AstronomyComputed<DailyAstronomyEvents>(
      result,
      _coverage.topocentricProvenance(site, height, targetId),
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
  Future<AstronomyOutcome<ObservingNight>> observingNightAtSite({
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (!site.hasValidCoordinates) return _invalidInput<ObservingNight>();
    final tz.Location zone;
    try {
      zone = tz.getLocation(site.timeZoneId);
    } on tz.LocationNotFoundException catch (error) {
      return _invalidInput<ObservingNight>(error);
    }
    final (:DateTime today, :DateTime? preceding) = observingNightDates(zone, instant);
    if (preceding != null) {
      final AstronomyOutcome<ObservingNight> previous = await _qualifiedNight(preceding, zone, site);
      if (previous is! AstronomyComputed<ObservingNight>) return previous;
      if (previous.value case final NightInterval night when instant.isBefore(night.end)) return previous;
    }
    return _qualifiedNight(today, zone, site);
  }

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  }) async {
    try {
      return _qualifiedNight(civilDate, tz.getLocation(site.timeZoneId), site);
    } on tz.LocationNotFoundException catch (error) {
      return _invalidInput<ObservingNight>(error);
    }
  }

  @override
  Future<ObservingNight> getObservingNight({
    required DateTime instant,
    required double lat,
    required double long,
  }) async =>
      _legacyValue(await observingNightAtSite(instant: instant, site: _coordinateSite(lat, long)));

  @override
  Future<ObservingNight> observingNightFor({
    required DateTime civilDate,
    required double lat,
    required double long,
  }) async =>
      _legacyValue(await observingNightForSite(civilDate: civilDate, site: _coordinateSite(lat, long)));

  Future<AstronomyOutcome<ObservingNight>> _qualifiedNight(
    DateTime civilDate,
    tz.Location zone,
    AstronomyObserverSite site,
  ) {
    const int sun = 10;
    final (DateTime frameStart, DateTime frameEnd) = ObservingNight.frame(zone, civilDate);
    return _withQualifiedWindow<ObservingNight>(
      site: site,
      start: frameStart,
      end: frameEnd,
      targetId: sun,
      compute: (SpkType2 kernel, AstronomyHeight height, JplEventWindow window) {
        final Map<DateTime, double> samples = <DateTime, double>{};
        Object? calculationError;
        double residual(DateTime utc) => samples.putIfAbsent(utc, () {
              if (utc.isBefore(window.startUtc) &&
                  (_coverage.topocentricTimeLimit(utc) != null ||
                      _coverage.kernelInstantLimit(kernel, utc, sun) != null)) {
                return double.nan;
              }
              try {
                final TopocentricFrame frame = _coverage.topocentricFrame(kernel, utc, site, height);
                return _evaluateBody(frame, sun).altitudeDegrees - sunEventAltitudeDegrees;
              } catch (error) {
                calculationError ??= error;
                return double.nan;
              }
            });
        final _QualifiedHorizonSearch search = _QualifiedHorizonSearch.search(window, residual);
        if (!search.isComplete) {
          return AstronomyFailure<ObservingNight>(
            AstronomyFailureKind.calculation,
            recoverable: false,
            cause: calculationError ?? search.uncertainty,
          );
        }

        final ObservingNight night = observingNightFromCrossings(
          zone: zone,
          civilDate: civilDate,
          crossings: search.crossings.map((AstronomyCrossing crossing) => HorizonEvent(
                crossing.kind == AstronomyCrossingKind.rise ? HorizonEventKind.rise : HorizonEventKind.set,
                crossing.utc,
              )),
          startsBelow:
              search.side == HorizonSide.below || search.crossings.firstOrNull?.kind == AstronomyCrossingKind.rise,
        );
        return AstronomyComputed<ObservingNight>(night, _coverage.topocentricProvenance(site, height, sun));
      },
    );
  }

  /// A whole-operation claim requires both endpoints and the interval between.
  Future<AstronomyOutcome<T>> _withQualifiedWindow<T>({
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
    required int? targetId,
    required AstronomyOutcome<T> Function(SpkType2, AstronomyHeight, JplEventWindow) compute,
  }) async {
    if (!site.hasValidCoordinates || end.isBefore(start)) return _invalidInput<T>();
    final JplEventWindow timeWindow = _coverage.qualifiedTimeWindow(start.toUtc(), end.toUtc());
    if (timeWindow.limit case final AstronomyCoverageLimit limit) return AstronomyDateUnsupported<T>(limit);
    final AstronomyHeight? height = _coverage.effectiveHeight(site);
    if (height == null) return _heightFailure<T>(site);
    final SpkType2 kernel;
    try {
      kernel = await _ready;
    } catch (error) {
      return _kernelFailure<T>(error);
    }
    final JplEventWindow window = _coverage.qualifiedKernelWindow(kernel, targetId, timeWindow);
    if (window.limit case final AstronomyCoverageLimit limit) return AstronomyDateUnsupported<T>(limit);
    try {
      return compute(kernel, height, window);
    } catch (error) {
      return AstronomyFailure<T>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
    }
  }

  static T _legacyValue<T>(AstronomyOutcome<T> outcome) => switch (outcome) {
        AstronomyComputed<T>(:final T value) => value,
        _ => throw StateError('Observing operation unavailable (${outcome.runtimeType})'),
      };
}

/// The numerical search isolates candidate roots in the nominal model and in
/// both edges of the qualified residual envelope. A crossing can survive an
/// unrelated failed span or a different region with unstable topology.
class _QualifiedHorizonSearch {
  const _QualifiedHorizonSearch(this.crossings, this.side, this.uncertainty);

  factory _QualifiedHorizonSearch.search(JplEventWindow window, double Function(DateTime) residual) {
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
    return _QualifiedHorizonSearch(certified, nominal.wholeWindowSide, uncertainty);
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
