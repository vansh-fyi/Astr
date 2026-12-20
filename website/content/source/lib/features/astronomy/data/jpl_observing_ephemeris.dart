import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../core/engine/ephemeris/horizon_events.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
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
/// Every operation uses the qualified UTC-as-UT1 and WGS84 ground-height
/// policy on an explicit site and returns a typed outcome; there is no
/// coordinate-only or untyped entry. Mars through Pluto refer to their
/// approved system barycentres.
class JplObservingEphemeris
    implements
        IObservingEphemeris,
        IFixedSkyObservingEphemeris,
        IHeliocentricObservingEphemeris,
        ISunObservingEphemeris {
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

  static double _eventAltitude(int target, HorizontalPosition p) => switch (target) {
        10 => sunEventAltitudeDegrees,
        301 => moonEventAltitudeDegrees(p.distanceKm),
        _ => pointEventAltitudeDegrees,
      };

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

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedSkyTrajectory({
    required FixedSkyInput input,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    if (!input.isValid) return _invalidInput<AstronomyTrajectory>();
    return _trajectory(site, start, end, null, (TopocentricFrame frame) => frame.fixedSky(input).$1, record: input);
  }

  @override
  Future<AstronomyOutcome<AstronomySkyPosition>> fixedSkyPosition({
    required FixedSkyInput input,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (!input.isValid) return _invalidInput<AstronomySkyPosition>();
    return _withQualifiedWindow<AstronomySkyPosition>(
      site: site,
      start: instant,
      end: instant,
      targetId: null,
      compute: (SpkType2 kernel, AstronomyHeight height, JplEventWindow window) {
        final (double altitude, double azimuth) =
            _coverage.topocentricFrame(kernel, window.startUtc, site, height).fixedSky(input);
        return AstronomyComputed<AstronomySkyPosition>(
          (utc: window.startUtc, altitudeDegrees: altitude, azimuthDegrees: azimuth),
          _coverage.topocentricProvenance(site, height, null, record: input),
        );
      },
    );
  }

  /// One unusable sample fails the whole curve with its cause. A curve is
  /// never cut short at a coverage limit or filled with assumed values.
  Future<AstronomyOutcome<AstronomyTrajectory>> _trajectory(
    AstronomyObserverSite site,
    DateTime start,
    DateTime end,
    int? targetId,
    double Function(TopocentricFrame) altitude, {
    FixedSkyInput? record,
  }) =>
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
            _coverage.topocentricProvenance(site, height, targetId, record: record),
          );
        },
      );

  @override
  Future<AstronomyOutcome<AstronomySunSighting Function(DateTime)>> sunOver({
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) =>
      _withQualifiedWindow<AstronomySunSighting Function(DateTime)>(
        site: site,
        start: start,
        end: end,
        targetId: _sun,
        compute: (SpkType2 kernel, AstronomyHeight height, JplEventWindow window) =>
            AstronomyComputed<AstronomySunSighting Function(DateTime)>(
          (DateTime utc) {
            if (utc.isBefore(window.startUtc) || utc.isAfter(window.endUtc)) {
              throw ArgumentError.value(utc, 'utc', 'Outside the interval asked for');
            }
            final HorizontalPosition seen =
                _evaluateBody(_coverage.topocentricFrame(kernel, utc, site, height), _sun);
            return (
              altitudeDegrees: seen.altitudeDegrees,
              azimuthDegrees: seen.azimuthDegrees,
              rangeKm: seen.distanceKm,
            );
          },
          _coverage.topocentricProvenance(site, height, _sun),
        ),
      );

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

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedSkyDailyEvents({
    required FixedSkyInput input,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (!input.isValid) return _invalidInput<DailyAstronomyEvents>();
    return _dailyEvents(instant, site, null, (TopocentricFrame frame) {
      final double altitude = frame.fixedSky(input).$1;
      return (altitude: altitude, residual: altitude - pointEventAltitudeDegrees);
    }, record: input);
  }

  @override
  Future<AstronomyOutcome<AstronomyHeliocentricSighting>> heliocentricSighting({
    required HeliocentricTarget target,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) =>
      _withQualifiedWindow<AstronomyHeliocentricSighting>(
        site: site,
        start: instant,
        end: instant,
        targetId: _sun,
        compute: (SpkType2 kernel, AstronomyHeight height, JplEventWindow window) {
          final TopocentricFrame frame = _coverage.topocentricFrame(kernel, window.startUtc, site, height);
          final HorizontalPosition seen = frame.aboutSun(target);
          final List<double> fromSun = target(frame.tdb - seen.lightTimeSeconds);
          return AstronomyComputed<AstronomyHeliocentricSighting>(
            (
              utc: window.startUtc,
              altitudeDegrees: seen.altitudeDegrees,
              azimuthDegrees: seen.azimuthDegrees,
              rangeKm: seen.distanceKm,
              targetSunKm: math.sqrt(fromSun.fold<double>(0, (double sum, double v) => sum + v * v)),
              observerSunKm: frame.sunDistanceKm,
            ),
            _heliocentricProvenance(site, height),
          );
        },
      );

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> heliocentricDailyEvents({
    required HeliocentricTarget target,
    required DateTime instant,
    required AstronomyObserverSite site,
    required double directionErrorDegrees,
  }) async {
    if (!directionErrorDegrees.isFinite || directionErrorDegrees < 0) return _invalidInput<DailyAstronomyEvents>();
    return _dailyEvents(
      instant,
      site,
      _sun,
      (TopocentricFrame frame) {
        final double altitude = frame.aboutSun(target).altitudeDegrees;
        return (altitude: altitude, residual: altitude - pointEventAltitudeDegrees);
      },
      provenance: (AstronomyHeight height) => _heliocentricProvenance(site, height),
      directionErrorDegrees: directionErrorDegrees,
    );
  }

  static const int _sun = 10;

  AstronomyProvenance _heliocentricProvenance(AstronomyObserverSite site, AstronomyHeight height) {
    final AstronomyProvenance base = _coverage.topocentricProvenance(site, height, null);
    return AstronomyProvenance(
      kernelSha256: base.kernelSha256,
      timeSource: base.timeSource,
      frame: 'Heliocentric ICRF orbit on the DE442s Sun; geometric WGS84 topocentric with light time and aberration',
      targetIdentity: AstronomyTargetIdentity.bodyCentre,
      site: site,
      height: height,
      earthRotation: base.earthRotation,
    );
  }

  Future<AstronomyOutcome<DailyAstronomyEvents>> _dailyEvents(
    DateTime instant,
    AstronomyObserverSite site,
    int? targetId,
    _EventSample Function(TopocentricFrame) evaluate, {
    FixedSkyInput? record,
    AstronomyProvenance Function(AstronomyHeight)? provenance,
    double directionErrorDegrees = 0,
  }) async {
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
      directionErrorDegrees > 0
          ? _withinDirectionError(result, (DateTime utc) => at(utc)?.altitude, directionErrorDegrees)
          : result,
      provenance?.call(height) ?? _coverage.topocentricProvenance(site, height, targetId, record: record),
    );
  }

  /// The time a published crossing may be wrong by, in minutes.
  static const int _crossingToleranceMinutes = 5;

  /// Extremes are sampled every ten minutes, which can miss this much.
  static const double _extremeSamplingDegrees = 0.1;

  /// Withholds what a direction wrong by [error] degrees could change.
  static DailyAstronomyEvents _withinDirectionError(
    DailyAstronomyEvents events,
    double? Function(DateTime) altitude,
    double error,
  ) {
    const Duration half = Duration(seconds: 30);
    final double minimumPerMinute = error / _crossingToleranceMinutes;
    bool steep(AstronomyCrossing crossing) {
      final double? before = altitude(crossing.utc.subtract(half));
      final double? after = altitude(crossing.utc.add(half));
      return before != null && after != null && (after - before).abs() >= minimumPerMinute;
    }

    final List<AstronomyCrossing> kept = events.crossings.where(steep).toList();
    final DateTime last = events.endUtc.subtract(const Duration(microseconds: 1));
    final List<double?> day = <double?>[
      for (DateTime t = events.startUtc; t.isBefore(last); t = t.add(const Duration(minutes: 10))) altitude(t),
      altitude(last),
    ];
    bool near(double? value) =>
        value == null || (value - pointEventAltitudeDegrees).abs() < error + _extremeSamplingDegrees;
    final List<double> known = day.whereType<double>().toList();
    final bool grazing = known.length != day.length ||
        near(day.first) ||
        near(day.last) ||
        near(known.reduce(math.max)) ||
        near(known.reduce(math.min));

    const AstronomyEventIndeterminate unsure = AstronomyEventIndeterminate(AstronomyEventUncertainty.modelSensitivity);
    bool withheld = false;
    AstronomyEventSlot slot(AstronomyCrossingKind kind, AstronomyEventSlot original) {
      final bool dropped = events.crossings.any((AstronomyCrossing c) => c.kind == kind && !kept.contains(c));
      if (dropped || (original is AstronomyEventAbsent && grazing)) {
        withheld = true;
        return events.limitation ?? unsure;
      }
      return original;
    }

    final AstronomyEventSlot rise = slot(AstronomyCrossingKind.rise, events.rise);
    final AstronomyEventSlot set = slot(AstronomyCrossingKind.set, events.set);
    final bool unsafeWholeDay = grazing && events.wholeDayState != null;
    final AstronomyEventIndeterminate? limitation = events.limitation ?? (withheld || unsafeWholeDay ? unsure : null);
    return DailyAstronomyEvents(
      startUtc: events.startUtc,
      endUtc: events.endUtc,
      crossings: kept,
      rise: rise,
      set: set,
      limitation: limitation,
      wholeDayState: limitation == null ? events.wholeDayState : null,
      peakAltitudeUtc: limitation == null ? events.peakAltitudeUtc : null,
    );
  }

  /// The day's culmination: the highest local altitude maximum strictly inside
  /// the window, refined by golden-section search.
  ///
  /// Every 10-minute sample that rises from the one before and does not fall
  /// to the one after (an edge sample against its one neighbour) is refined
  /// between the samples beside it, so a culmination minutes after the start
  /// or before the end is still the peak, and a day with two culminations
  /// keeps the higher one (WR-02). A refinement that settles on the window's
  /// edge is the slope of a culmination outside the day, not a peak. Null when
  /// the day holds no maximum inside it, or a sample is not finite.
  static DateTime? _peakAltitude(double Function(DateTime) altitude, DateTime start, DateTime end) {
    const Duration step = Duration(minutes: 10);
    const Duration edge = Duration(seconds: 1);
    final List<DateTime> times = <DateTime>[
      for (DateTime t = start; t.isBefore(end); t = t.add(step)) t,
      end,
    ];
    final List<double> altitudes = <double>[];
    for (final DateTime t in times) {
      final double a = altitude(t);
      if (!a.isFinite) return null;
      altitudes.add(a);
    }
    DateTime? best;
    double bestAltitude = double.negativeInfinity;
    final int last = times.length - 1;
    for (int i = 0; i <= last; i++) {
      final bool rising = i == 0 || altitudes[i] > altitudes[i - 1];
      final bool notFalling = i == last || altitudes[i] >= altitudes[i + 1];
      if (!rising || !notFalling) continue;
      final (DateTime, double)? peak =
          _refineMaximum(altitude, times[i == 0 ? 0 : i - 1], times[i == last ? last : i + 1]);
      if (peak == null) return null;
      final (DateTime time, double peakAltitude) = peak;
      if (time.difference(start) <= edge || end.difference(time) <= edge) continue;
      if (peakAltitude > bestAltitude) {
        best = time;
        bestAltitude = peakAltitude;
      }
    }
    return best;
  }

  /// The highest point between [from] and [to] by golden-section search to
  /// one second, with its altitude. Null when a sample is not finite.
  static (DateTime, double)? _refineMaximum(double Function(DateTime) altitude, DateTime from, DateTime to) {
    double lo = from.microsecondsSinceEpoch.toDouble();
    double hi = to.microsecondsSinceEpoch.toDouble();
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
    final DateTime peak = time((lo + hi) / 2);
    final double peakAltitude = altitude(peak);
    return peakAltitude.isFinite ? (peak, peakAltitude) : null;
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
