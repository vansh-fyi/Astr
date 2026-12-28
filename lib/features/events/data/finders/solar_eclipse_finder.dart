import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';

import '../../../../core/engine/ephemeris/earth_orientation.dart';
import '../../../../core/engine/ephemeris/ephemeris_time.dart';
import '../../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../../core/engine/ephemeris/light_time.dart';
import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../../core/engine/ephemeris/stellar_aberration.dart';
import '../../../../core/error/failure.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';
import '../scan_refine.dart';
import 'lunar_eclipse_finder.dart';
import 'moon_phase_finder.dart';

/// The shadow axis of the Moon in the fundamental plane (the plane through
/// Earth's centre perpendicular to the axis) at one instant. Lengths are in
/// Earth equatorial radii.
///
/// `gammaAbs` is the distance of Earth's centre from the axis, `penumbra` and
/// `umbra` the radii of the penumbra and umbra at that plane (the umbral radius
/// is negative when the cone's vertex is short of the plane: an antumbra), and
/// `tanF2` the tangent of the umbral cone's half-angle, which is how fast the
/// umbral radius grows per radius of height above the plane.
typedef SolarShadowElements = ({
  double gammaAbs,
  double penumbra,
  double umbra,
  double tanF2
});

/// Which kind of solar eclipse, at greatest eclipse.
enum SolarEclipseKind {
  /// The axis misses the umbra's reach of Earth: only the penumbra touches it.
  partial,

  /// The umbral cone's vertex is short of Earth along the whole central line.
  annular,

  /// The umbra reaches Earth along the whole central line.
  total,

  /// The vertex pierces Earth along part of the central line: annular where it
  /// does not, total where it does.
  hybrid;

  /// The name an event carries.
  String get eventName => switch (this) {
        partial => 'Partial Solar Eclipse',
        annular => 'Annular Solar Eclipse',
        total => 'Total Solar Eclipse',
        hybrid => 'Hybrid Solar Eclipse',
      };
}

/// One solar eclipse as a global event. A site's local contacts are not part
/// of it: this is the geometry of the shadow axis and the penumbra on Earth, the
/// same for everyone.
class SolarEclipse {
  const SolarEclipse({
    required this.kind,
    required this.greatestUtc,
    required this.gamma,
    required this.penumbralRadius,
    required this.umbralRadius,
    required this.firstPenumbralContactUtc,
    required this.lastPenumbralContactUtc,
  });

  final SolarEclipseKind kind;

  /// The instant the axis of the Moon's shadow passes closest to Earth's centre.
  final DateTime greatestUtc;

  /// That distance in Earth equatorial radii, positive when the axis crosses
  /// the fundamental plane north of Earth's centre.
  final double gamma;

  /// Radii of the penumbra and umbra at the fundamental plane at greatest
  /// eclipse, in Earth equatorial radii (the umbral one is negative for an
  /// antumbra).
  final double penumbralRadius;
  final double umbralRadius;

  /// First and last instant the penumbra touches Earth: the global span of the
  /// eclipse.
  final DateTime firstPenumbralContactUtc;
  final DateTime lastPenumbralContactUtc;
}

/// Global solar eclipses on the DE442s chain (D-02).
///
/// The convention is the one the owner recorded as OQ-6 for lunar eclipses
/// (`19-OWNER-DECISIONS.md`) and the NASA catalogues share: the Moon's radius
/// is [LunarEclipseFinder.moonRadiusEarthRadii] Earth equatorial radii, and the
/// Earth and Sun radii are [LunarEclipseFinder.earthEquatorialRadiusKm] and
/// [LunarEclipseFinder.sunRadiusKm] (the pinned NAIF `pck00011.tpc`). The
/// catalogue publishes no numeric Sun radius.
///
/// The shadow axis is the line through the Moon's centre (geometric, where it
/// is at the instant) and the Sun's apparent centre (light time and annual
/// aberration, as for a lunar eclipse). With `d` their distance, the half-angles
/// of the penumbral and umbral cones are `sin f1 = (Rs + Rm) / d` and
/// `sin f2 = (Rs - Rm) / d`, and with `zeta` the Moon's height above the
/// fundamental plane toward the Sun the radii at the plane are
///
///     l1 = (zeta * tan f1 + Rm / cos f1) / Re
///     l2 = (Rm / cos f2 - zeta * tan f2) / Re
///
/// Gamma is the distance of the axis from Earth's centre in Earth radii, signed
/// north (positive) or south by which side of the fundamental plane's origin
/// the axis crosses it, north being the projection of the pole of date.
/// Greatest eclipse, the catalogue's definition, is the instant gamma is least.
///
/// A new moon is an eclipse when gamma is under one plus the penumbral radius;
/// it is partial when gamma is not under one plus the size of the umbral radius,
/// and otherwise total when the umbral radius is not negative, and when it is
/// negative annular or, if it turns positive within the height of the central
/// line (`sqrt(1 - gamma^2)` times `tan f2`), hybrid. Earth is taken as a
/// sphere of one equatorial radius (its polar radius is 0.3 percent smaller), so
/// an eclipse within about 0.003 of a limit could be classed differently by a
/// catalogue that models the flattening; none in the reference is that close.
///
/// The event is bounded: its occurrence is the greatest eclipse, its allowed
/// window is the global span of the penumbra on Earth (first to last instant
/// gamma equals one plus the penumbral radius) and the Sun is its one target.
/// The window says when the eclipse is under way somewhere on Earth, not when
/// it can be seen from a site. No eye-safety advice or wording is added here.
///
/// This finder is registered in `defaultEventFinders()` by plan 19-34, together with the local contacts
/// (`solarEclipseLocal`), the rule that rates a solar eclipse on the window of the place and the daytime cloud
/// rule, so no solar eclipse is listed unrated. Reference: docs/celestial-events.md,
/// docs/data/events-eclipse-reference.json (`solarEclipses`).
class SolarEclipseFinder implements EventFinder {
  const SolarEclipseFinder();

  /// How far either side of a new moon (the instant the Moon and Sun share an
  /// ecliptic longitude) gamma's minimum is searched.
  static const Duration greatestSearchHalfWidth = Duration(hours: 6);

  /// How far either side of greatest eclipse a penumbral contact is searched.
  /// The longest global penumbral phase is about 6.5 hours, so a contact is under
  /// 3.3 hours away.
  static const Duration contactSearchHalfWidth = Duration(hours: 6);

  @override
  Set<EventType> get types => const <EventType>{EventType.solarEclipse};

  @override
  EventKind get kind => EventKind.bounded;

  /// An eclipse whose greatest instant is just outside the span can have its
  /// penumbral span reach in: the longest half-width is under 3.3 hours.
  @override
  Duration get windowMargin => const Duration(hours: 4);

  static double _norm(List<double> v) =>
      math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);

  /// The Moon's geocentric position and the Sun's apparent geocentric position
  /// (km, J2000) at [utc], the two places the shadow axis passes through.
  static (List<double>, List<double>) _places(SpkType2 kernel, DateTime utc) {
    final DateTime instant = utc.toUtc();
    final double tdb =
        EphemerisTime.utcToTdbSeconds(instant, LeapSeconds.at(instant).offset);
    final List<double> moon = kernel.state(301, 399, tdb);
    final List<double> sunLightTime = lightTimeCorrectedPosition(
      kernel: kernel,
      target: 10,
      observer: 399,
      receptionTdbSeconds: tdb,
    ).j2000Km;
    final List<double> sun = stellarAberration(
      positionKm: sunLightTime,
      observerBarycentricVelocityKmPerSecond:
          kernel.state(399, 0, tdb).sublist(3, 6),
    );
    return (<double>[moon[0], moon[1], moon[2]], sun);
  }

  /// The shadow elements at [utc], without gamma's sign.
  static SolarShadowElements elementsAt(SpkType2 kernel, DateTime utc) {
    final (List<double> m, List<double> s) = _places(kernel, utc);
    return _elements(m, s).$1;
  }

  /// The elements and the unit axis direction (from Earth's centre toward the
  /// Sun side) and the Moon's closest-approach point in the fundamental plane.
  static (SolarShadowElements, List<double>, List<double>) _elements(
      List<double> m, List<double> s) {
    const double re = LunarEclipseFinder.earthEquatorialRadiusKm;
    const double rm = LunarEclipseFinder.moonRadiusEarthRadii * re;
    const double rs = LunarEclipseFinder.sunRadiusKm;
    final List<double> axis = <double>[s[0] - m[0], s[1] - m[1], s[2] - m[2]];
    final double distance = _norm(axis);
    final List<double> z = <double>[
      axis[0] / distance,
      axis[1] / distance,
      axis[2] / distance
    ];
    // The Moon's height above the fundamental plane, and the point where the axis crosses it.
    final double zeta = m[0] * z[0] + m[1] * z[1] + m[2] * z[2];
    final List<double> point = <double>[
      m[0] - zeta * z[0],
      m[1] - zeta * z[1],
      m[2] - zeta * z[2]
    ];
    final double sinF1 = (rs + rm) / distance;
    final double sinF2 = (rs - rm) / distance;
    final double cosF1 = math.sqrt(1 - sinF1 * sinF1);
    final double cosF2 = math.sqrt(1 - sinF2 * sinF2);
    final double tanF1 = sinF1 / cosF1;
    final double tanF2 = sinF2 / cosF2;
    return (
      (
        gammaAbs: _norm(point) / re,
        penumbra: (zeta * tanF1 + rm / cosF1) / re,
        umbra: (rm / cosF2 - zeta * tanF2) / re,
        tanF2: tanF2,
      ),
      z,
      point,
    );
  }

  /// Gamma with its sign at [utc]: positive when the axis crosses the
  /// fundamental plane north of Earth's centre, north being the projection of
  /// the pole of date (true equator and equinox, IAU 2006/2000B).
  static double gammaAt(SpkType2 kernel, DateTime utc) {
    final (List<double> m, List<double> s) = _places(kernel, utc);
    final (SolarShadowElements elements, List<double> z, List<double> point) =
        _elements(m, s);
    final Matrix3 pn = precessionNutationMatrix(
        2451545, SolarSystemGeometry.ttDaysOf(utc.toUtc()));
    final List<double> pole = pn[2];
    // east = pole x z, north = z x east (both unit once east is normalised).
    final List<double> east = <double>[
      pole[1] * z[2] - pole[2] * z[1],
      pole[2] * z[0] - pole[0] * z[2],
      pole[0] * z[1] - pole[1] * z[0],
    ];
    final double eastNorm = _norm(east);
    final List<double> e = <double>[
      east[0] / eastNorm,
      east[1] / eastNorm,
      east[2] / eastNorm
    ];
    final List<double> north = <double>[
      z[1] * e[2] - z[2] * e[1],
      z[2] * e[0] - z[0] * e[2],
      z[0] * e[1] - z[1] * e[0],
    ];
    final double northward =
        point[0] * north[0] + point[1] * north[1] + point[2] * north[2];
    return northward < 0 ? -elements.gammaAbs : elements.gammaAbs;
  }

  /// The kind of eclipse for the elements at greatest eclipse, or null when the
  /// penumbra does not reach Earth.
  static SolarEclipseKind? classify(SolarShadowElements e) {
    if (e.gammaAbs >= 1 + e.penumbra) return null;
    if (e.gammaAbs >= 1 + e.umbra.abs()) return SolarEclipseKind.partial;
    if (e.umbra >= 0) return SolarEclipseKind.total;
    final double height = math.sqrt(math.max(0, 1 - e.gammaAbs * e.gammaAbs));
    return e.umbra + height * e.tanF2 > 0
        ? SolarEclipseKind.hybrid
        : SolarEclipseKind.annular;
  }

  /// Every solar eclipse whose greatest eclipse lies in `[startUtc, endUtc)`, in
  /// time order, with its global penumbral span.
  Future<List<SolarEclipse>> findEclipses(
      SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    // Greatest eclipse is within hours of the new moon; the margin keeps a new
    // moon just outside the span from being missed.
    const Duration margin = Duration(hours: 8);
    final List<(int, DateTime)> newMoons = await findCrossings(
      quantity: (DateTime utc) =>
          MoonPhaseFinder.elongationDegrees(kernel, utc),
      fromUtc: startUtc.subtract(margin),
      toUtc: endUtc.add(margin),
      step: MoonPhaseFinder.scanStep,
      targets: const <double>[0],
    );
    final List<SolarEclipse> found = <SolarEclipse>[];
    for (final (int _, DateTime newMoon) in newMoons) {
      final SolarEclipse? eclipse = _eclipseAround(kernel, newMoon);
      if (eclipse == null) continue;
      final bool inSpan = !eclipse.greatestUtc.isBefore(startUtc) && eclipse.greatestUtc.isBefore(endUtc);
      if (!inSpan) continue;
      found.add(eclipse);
      // Let the event loop run between new moons.
      await Future<void>.delayed(Duration.zero);
    }
    found.sort((SolarEclipse a, SolarEclipse b) =>
        a.greatestUtc.compareTo(b.greatestUtc));
    return found;
  }

  @override
  Future<List<CelestialEvent>> find(
          SpkType2 kernel, DateTime startUtc, DateTime endUtc) async =>
      <CelestialEvent>[
        for (final SolarEclipse eclipse
            in await findEclipses(kernel, startUtc, endUtc))
          eventFor(eclipse),
      ];

  /// The one place a solar eclipse event is built.
  static CelestialEvent eventFor(SolarEclipse eclipse) =>
      CelestialEvent.bounded(
        id: 'solar-eclipse-${eclipse.kind.name}-${eventIdInstant(eclipse.greatestUtc)}',
        type: EventType.solarEclipse,
        name: eclipse.kind.eventName,
        occurrenceUtc: eclipse.greatestUtc,
        startUtc: eclipse.firstPenumbralContactUtc,
        endUtc: eclipse.lastPenumbralContactUtc,
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.sun)],
      );

  SolarEclipse? _eclipseAround(SpkType2 kernel, DateTime newMoon) {
    double gammaAbsAt(DateTime utc) => elementsAt(kernel, utc).gammaAbs;
    final Extremum greatest = _orThrow(refineExtremum(
      quantity: gammaAbsAt,
      from: newMoon.subtract(greatestSearchHalfWidth),
      to: newMoon.add(greatestSearchHalfWidth),
      maximize: false,
    ));
    final DateTime peak = greatest.time;
    final SolarShadowElements atPeak = elementsAt(kernel, peak);
    final SolarEclipseKind? kind = classify(atPeak);
    if (kind == null) return null;
    // Negative while the penumbra overlaps Earth.
    double penumbralMargin(DateTime utc) {
      final SolarShadowElements e = elementsAt(kernel, utc);
      return e.gammaAbs - (1 + e.penumbra);
    }

    return SolarEclipse(
      kind: kind,
      greatestUtc: peak,
      gamma: gammaAt(kernel, peak),
      penumbralRadius: atPeak.penumbra,
      umbralRadius: atPeak.umbra,
      firstPenumbralContactUtc: _contact(penumbralMargin, peak, before: true),
      lastPenumbralContactUtc: _contact(penumbralMargin, peak, before: false),
    );
  }

  /// The instant [margin] (negative at [peak]) turns positive, searched on one
  /// side of [peak].
  static DateTime _contact(double Function(DateTime) margin, DateTime peak,
      {required bool before}) {
    final DateTime outer = before
        ? peak.subtract(contactSearchHalfWidth)
        : peak.add(contactSearchHalfWidth);
    return _orThrow(refineRoot(
      quantity: margin,
      bracket: RootBracket(
        start: before ? outer : peak,
        end: before ? peak : outer,
        increasing: !before,
      ),
    ));
  }

  static T _orThrow<T>(Either<ScanFailure, T> result) => result.fold(
        (ScanFailure failure) =>
            throw EventFinderException(CalculationFailure(failure.message)),
        (T value) => value,
      );
}
