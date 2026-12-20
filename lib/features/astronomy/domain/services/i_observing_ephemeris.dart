import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../entities/astronomy_observer_site.dart';
import '../entities/astronomy_outcome.dart';
import '../entities/celestial_body.dart';
import '../entities/observing_night.dart';

/// The observing service: every operation takes an explicitly identified
/// observer site and returns a typed [AstronomyOutcome] with provenance.
/// Unsupported dates, a required verified height and failures each keep their
/// own outcome, so no caller can read one of them as a computed absence.
///
/// Since 11-07 this is the only observing interface. The coordinate-only
/// methods (rise/set/transit maps, raw curves, the moon value and the
/// untyped nights) and their compatibility projections are removed.
/// [IObservingEphemeris] is the same interface under its stable name.
abstract interface class IQualifiedObservingEphemeris {
  /// Starts the shared kernel load. Startup awaits it to name its stage and
  /// records a failure as a limitation; operations never depend on it.
  Future<void> init();

  /// The observer-local civil day that contains [instant].
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  /// Standard events for stored J2000 right ascension and declination in degrees.
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedDailyEvents({
    required double ra,
    required double dec,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  Future<AstronomyOutcome<ObservingNight>> observingNightAtSite({
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  });

  /// Geometric altitude from [start] through [end] inclusive. Every sample
  /// and both kernel endpoints must lie inside the supported interval.
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });

  /// [altitudeTrajectory] for a stored J2000 direction in degrees.
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });
}

/// Geometric altitude and azimuth (from north through east) at one instant.
typedef AstronomySkyPosition = ({DateTime utc, double altitudeDegrees, double azimuthDegrees});

/// An opt-in companion to [IQualifiedObservingEphemeris] for catalogue records
/// with an epoch and measured motion (docs/fixed-sky-qualification.md). The
/// direction is evaluated again at every instant used, with the same site,
/// height, date and kernel limits as the stored-direction operations. An
/// invalid record is invalid input.
abstract interface class IFixedSkyObservingEphemeris {
  Future<AstronomyOutcome<AstronomySkyPosition>> fixedSkyPosition({
    required FixedSkyInput input,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  /// [IQualifiedObservingEphemeris.fixedDailyEvents] for a catalogue record.
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedSkyDailyEvents({
    required FixedSkyInput input,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  /// [IQualifiedObservingEphemeris.fixedTrajectory] for a catalogue record.
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedSkyTrajectory({
    required FixedSkyInput input,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });
}

/// A target known about the Sun: its ICRF position in km at a TDB instant,
/// counted in seconds from J2000.
typedef HeliocentricTarget = List<double> Function(double tdbSeconds);

/// Where a [HeliocentricTarget] appears, with the three distances its
/// brightness depends on. [rangeKm] is from the observer at emission time.
typedef AstronomyHeliocentricSighting = ({
  DateTime utc,
  double altitudeDegrees,
  double azimuthDegrees,
  double rangeKm,
  double targetSunKm,
  double observerSunKm,
});

/// A companion to [IQualifiedObservingEphemeris] for comets and asteroids
/// (docs/small-body-qualification.md). The caller owns the orbit model and its
/// limits. The site, height, date, Sun-kernel and event rules are the same as
/// for the other operations.
abstract interface class IHeliocentricObservingEphemeris {
  Future<AstronomyOutcome<AstronomyHeliocentricSighting>> heliocentricSighting({
    required HeliocentricTarget target,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  /// Standard −34′ rise and set for a direction that may be wrong by up to
  /// [directionErrorDegrees]. A crossing that such an error would move by more
  /// than five minutes is indeterminate, and so is an absent event on a day
  /// that comes within that error of the horizon at its extremes or midnights.
  Future<AstronomyOutcome<DailyAstronomyEvents>> heliocentricDailyEvents({
    required HeliocentricTarget target,
    required DateTime instant,
    required AstronomyObserverSite site,
    required double directionErrorDegrees,
  });
}

/// The Sun from a site at one instant: geometric altitude (no refraction),
/// azimuth from north through east, and range.
typedef AstronomySunSighting = ({double altitudeDegrees, double azimuthDegrees, double rangeKm});

/// A companion to [IQualifiedObservingEphemeris] for a caller that needs the
/// Sun at many instants of one interval, such as a satellite pass.
// ignore: one_member_abstracts
abstract interface class ISunObservingEphemeris {
  /// The Sun from [start] through [end]. The whole interval is checked once by
  /// the site, height, date and kernel rules of the other operations. The
  /// returned function answers any instant inside it and throws outside it.
  Future<AstronomyOutcome<AstronomySunSighting Function(DateTime)>> sunOver({
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });
}

/// The stable public name of the one typed observing interface. Startup and
/// the migrated feature callers read the same instance through
/// `observingEphemerisProvider` and `qualifiedObservingEphemerisProvider`.
typedef IObservingEphemeris = IQualifiedObservingEphemeris;
