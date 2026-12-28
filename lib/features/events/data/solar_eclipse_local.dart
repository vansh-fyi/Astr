import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';

import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
import '../../../core/error/failure.dart';
import '../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../astronomy/domain/entities/astronomy_outcome.dart';
import '../domain/entities/celestial_event.dart';
import '../domain/entities/event_type.dart';
import 'event_finder.dart';
import 'finders/lunar_eclipse_finder.dart';
import 'scan_refine.dart';

/// One solar eclipse as one site sees it (Phase 19 plan 34; D-02, CONTEXT "restricted contact times").
///
/// The times are UTC. [secondContactUtc] and [thirdContactUtc] exist only when the site is inside the
/// umbra or antumbra (a total or annular phase), and are null for a partial eclipse there. The altitudes
/// are the Sun's geometric altitude (no refraction) at the first contact, the maximum and the last.
class SolarEclipseLocal {
  const SolarEclipseLocal({
    required this.firstContactUtc,
    required this.maximumUtc,
    required this.lastContactUtc,
    required this.magnitude,
    required this.obscuration,
    required this.firstContactSunAltitudeDegrees,
    required this.maximumSunAltitudeDegrees,
    required this.lastContactSunAltitudeDegrees,
    this.secondContactUtc,
    this.thirdContactUtc,
  });

  /// C1: the Moon's limb first touches the Sun's.
  final DateTime firstContactUtc;

  /// C2 and C3: the start and the end of the total or annular phase, or null for a partial one.
  final DateTime? secondContactUtc;
  final DateTime? thirdContactUtc;

  /// The instant the centres are nearest.
  final DateTime maximumUtc;

  /// C4: the Moon's limb last touches the Sun's.
  final DateTime lastContactUtc;

  /// The fraction of the Sun's diameter the Moon covers at the maximum. One or more is a total eclipse.
  final double magnitude;

  /// The fraction of the Sun's disc the Moon covers at the maximum.
  final double obscuration;

  final double firstContactSunAltitudeDegrees;
  final double maximumSunAltitudeDegrees;
  final double lastContactSunAltitudeDegrees;

  /// Whether the site sees the total or annular phase.
  bool get isCentral => secondContactUtc != null && thirdContactUtc != null;
}

/// What the localizer found for one eclipse at one site.
sealed class SolarEclipseLocalOutcome {
  const SolarEclipseLocalOutcome();
}

/// The eclipse is visible from the site, with its local circumstances.
final class SolarEclipseLocalFound extends SolarEclipseLocalOutcome {
  const SolarEclipseLocalFound(this.local);

  final SolarEclipseLocal local;
}

/// The Moon never covers any of the Sun from the site: the angular separation of their centres never falls
/// below the sum of their angular radii. Evidence was complete, so this is "not visible", not a failure.
final class SolarEclipseLocalAbsent extends SolarEclipseLocalOutcome {
  const SolarEclipseLocalAbsent();
}

/// A time of the eclipse is outside the qualified Earth-rotation or time-scale range, so no local contact is
/// computed or guessed (the global event is still listed).
final class SolarEclipseLocalUnsupported extends SolarEclipseLocalOutcome {
  const SolarEclipseLocalUnsupported(this.limit);

  final AstronomyCoverageLimit limit;
}

/// The WGS84 site the qualified topocentric chain reads for [site] at [height]. The ellipsoid is the one
/// `JplOperationCoverage.topocentricFrame` uses.
ObservingSite observingSiteFor(AstronomyObserverSite site, AstronomyHeight height) => ObservingSite(
      latitudeDegrees: site.latitudeDegrees,
      longitudeDegrees: site.longitudeDegrees,
      ellipsoidHeightMetres: height.metres,
      equatorialRadiusKm: 6378.137,
      flattening: 1 / 298.257223563,
    );

/// The qualified-time check of a window: the typed limit when any instant of `[fromUtc, toUtc]` is outside the
/// qualified time-scale or Earth-rotation range, else null. The app passes
/// `JplOperationCoverage.qualifiedTimeWindow(...).limit`, so the Earth-rotation end and the verified
/// leap-second limit are that class's alone; this file reads no range of its own and so also runs under a
/// plain `dart run` (the validator), which `JplOperationCoverage` cannot.
typedef SolarTimeLimit = AstronomyCoverageLimit? Function(DateTime fromUtc, DateTime toUtc);

/// How far outside the global penumbral span the search reaches: a site's first contact cannot precede
/// the penumbra's first touch of Earth, so this only absorbs the span's own rounding (Earth is a sphere in
/// the global finder, an ellipsoid here).
const Duration _spanPad = Duration(minutes: 5);

/// The scan step that isolates the separation's single minimum. The Moon moves about 0.55 degrees an hour
/// relative to the Sun, always faster than the site's parallax motion (at most about 0.25 degrees an hour),
/// so the separation has one minimum in the span and 2 minutes cannot step over it.
const Duration _scanStep = Duration(minutes: 2);

const double _toleranceSeconds = 0.01;

typedef _Sky = ({
  double separation,
  double sunRadius,
  double moonRadius,
  double sunAltitudeDegrees,
});

/// The local circumstances of [event] (a solar eclipse) at [site].
///
/// The Sun and the Moon are the qualified topocentric directions (reception light time, stellar and
/// diurnal aberration, WGS84 site, IAU 2006/2000B Earth orientation with UT1 = UTC and no polar motion; no
/// refraction). The angular radii follow from the recorded constants (`LunarEclipseFinder` OQ-6 values)
/// and the topocentric distances. C1 and C4 are where the angular separation of the centres equals the sum
/// of the radii, C2 and C3 where it equals their difference, and the maximum is the separation's minimum.
///
/// Times past the qualified Earth-rotation range (`JplOperationCoverage.rotationEndUtc`, or the verified
/// leap-second limit) give [SolarEclipseLocalUnsupported], through [timeLimit] (checked over the whole padded
/// span, so an eclipse that straddles the end is unsupported as a whole); the search is never run on them. The result is
/// model output on one kernel and one convention, not an observation. Throws [EventFinderException] when a
/// refinement fails.
SolarEclipseLocalOutcome solarEclipseLocal(
  SpkType2 kernel,
  CelestialEvent event,
  ObservingSite site, {
  required SolarTimeLimit timeLimit,
}) {
  if (event.type != EventType.solarEclipse) {
    throw ArgumentError.value(event.type, 'event', 'Local circumstances are for a solar eclipse');
  }
  final DateTime? spanStart = event.allowedStartUtc?.toUtc();
  final DateTime? spanEnd = event.allowedEndUtc?.toUtc();
  if (spanStart == null || spanEnd == null) {
    throw ArgumentError.value(event, 'event', 'A solar eclipse has a global span');
  }
  final DateTime from = spanStart.subtract(_spanPad);
  final DateTime to = spanEnd.add(_spanPad);
  final AstronomyCoverageLimit? limit = timeLimit(from, to);
  if (limit != null) return SolarEclipseLocalUnsupported(limit);

  const double earthKm = LunarEclipseFinder.earthEquatorialRadiusKm;
  const double sunKm = LunarEclipseFinder.sunRadiusKm;
  const double moonKm = LunarEclipseFinder.moonRadiusEarthRadii * earthKm;

  _Sky sky(DateTime utc) {
    final TopocentricFrame frame = TopocentricFrame(
      kernel: kernel,
      utc: utc,
      utcTaiOffset: LeapSeconds.at(utc).offset,
      ut1MinusUtcSeconds: 0,
      site: site,
    );
    final HorizontalPosition sun = frame.body(10);
    final HorizontalPosition moon = frame.body(301);
    return (
      separation: _separation(sun, moon),
      sunRadius: math.asin(sunKm / sun.distanceKm),
      moonRadius: math.asin(moonKm / moon.distanceKm),
      sunAltitudeDegrees: sun.altitudeDegrees,
    );
  }

  double separation(DateTime utc) => sky(utc).separation;
  double outer(DateTime utc) {
    final _Sky s = sky(utc);
    return s.separation - (s.sunRadius + s.moonRadius);
  }

  double inner(DateTime utc) {
    final _Sky s = sky(utc);
    return s.separation - (s.sunRadius - s.moonRadius).abs();
  }

  // The scan locates the single minimum; the golden-section search refines it.
  final int fromUs = from.microsecondsSinceEpoch;
  final int toUs = to.microsecondsSinceEpoch;
  final int stepUs = _scanStep.inMicroseconds;
  final int count = ((toUs - fromUs) + stepUs - 1) ~/ stepUs;
  final List<DateTime> times = <DateTime>[
    for (int i = 0; i <= count; i++)
      DateTime.fromMicrosecondsSinceEpoch(math.min(fromUs + i * stepUs, toUs), isUtc: true),
  ];
  int nearest = 0;
  double nearestValue = double.infinity;
  for (int i = 0; i < times.length; i++) {
    final double value = separation(times[i]);
    if (value < nearestValue) {
      nearestValue = value;
      nearest = i;
    }
  }
  if (nearest == 0 || nearest == times.length - 1) {
    // The minimum at an edge of the padded span is a geometry this search was not built for: fail, never guess.
    if (outer(times[nearest]) >= 0) return const SolarEclipseLocalAbsent();
    throw const EventFinderException(CalculationFailure('The local eclipse is not inside its global span.'));
  }
  final Extremum minimum = _orThrow(refineExtremum(
    quantity: separation,
    from: times[nearest - 1],
    to: times[nearest + 1],
    maximize: false,
  ));
  final DateTime maximum = minimum.time;
  final _Sky atMaximum = sky(maximum);
  if (atMaximum.separation >= atMaximum.sunRadius + atMaximum.moonRadius) {
    return const SolarEclipseLocalAbsent();
  }

  DateTime contact(double Function(DateTime) margin, {required bool before}) => _orThrow(refineRoot(
        quantity: margin,
        bracket: before
            ? RootBracket(start: from, end: maximum, increasing: false)
            : RootBracket(start: maximum, end: to, increasing: true),
        toleranceSeconds: _toleranceSeconds,
      ));

  final DateTime first = contact(outer, before: true);
  final DateTime last = contact(outer, before: false);
  final bool central = inner(maximum) < 0;
  return SolarEclipseLocalFound(SolarEclipseLocal(
    firstContactUtc: first,
    secondContactUtc: central ? contact(inner, before: true) : null,
    maximumUtc: maximum,
    thirdContactUtc: central ? contact(inner, before: false) : null,
    lastContactUtc: last,
    magnitude: (atMaximum.sunRadius + atMaximum.moonRadius - atMaximum.separation) / (2 * atMaximum.sunRadius),
    obscuration: solarObscuration(atMaximum.separation, atMaximum.sunRadius, atMaximum.moonRadius),
    firstContactSunAltitudeDegrees: sky(first).sunAltitudeDegrees,
    maximumSunAltitudeDegrees: atMaximum.sunAltitudeDegrees,
    lastContactSunAltitudeDegrees: sky(last).sunAltitudeDegrees,
  ));
}

/// The fraction of the Sun's disc (angular radius [sunRadius]) the Moon's disc ([moonRadius]) covers when
/// their centres are [separation] apart, all in radians: the area of the lens of two overlapping discs.
double solarObscuration(double separation, double sunRadius, double moonRadius) {
  if (separation >= sunRadius + moonRadius) return 0;
  if (separation <= (sunRadius - moonRadius).abs()) {
    return moonRadius >= sunRadius ? 1 : math.pow(moonRadius / sunRadius, 2).toDouble();
  }
  final double a = sunRadius * sunRadius *
      math.acos((separation * separation + sunRadius * sunRadius - moonRadius * moonRadius) /
          (2 * separation * sunRadius));
  final double b = moonRadius * moonRadius *
      math.acos((separation * separation + moonRadius * moonRadius - sunRadius * sunRadius) /
          (2 * separation * moonRadius));
  final double c = 0.5 *
      math.sqrt((-separation + sunRadius + moonRadius) *
          (separation + sunRadius - moonRadius) *
          (separation - sunRadius + moonRadius) *
          (separation + sunRadius + moonRadius));
  return (a + b - c) / (math.pi * sunRadius * sunRadius);
}

/// The angle between two apparent directions, radians.
double _separation(HorizontalPosition a, HorizontalPosition b) {
  List<double> unit(HorizontalPosition p) {
    final double alt = p.altitudeDegrees * math.pi / 180;
    final double az = p.azimuthDegrees * math.pi / 180;
    return <double>[math.cos(alt) * math.cos(az), math.cos(alt) * math.sin(az), math.sin(alt)];
  }

  final List<double> u = unit(a);
  final List<double> v = unit(b);
  final double dot = u[0] * v[0] + u[1] * v[1] + u[2] * v[2];
  final double cx = u[1] * v[2] - u[2] * v[1];
  final double cy = u[2] * v[0] - u[0] * v[2];
  final double cz = u[0] * v[1] - u[1] * v[0];
  return math.atan2(math.sqrt(cx * cx + cy * cy + cz * cz), dot);
}

T _orThrow<T>(Either<ScanFailure, T> result) => result.fold(
      (ScanFailure failure) => throw EventFinderException(CalculationFailure(failure.message)),
      (T value) => value,
    );
