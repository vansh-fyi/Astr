import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';

import '../../../../core/engine/ephemeris/ephemeris_time.dart';
import '../../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../../core/engine/ephemeris/light_time.dart';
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
import 'moon_phase_finder.dart';

/// The shadow geometry at one instant, in degrees: the Moon centre's angular
/// distance from the shadow axis, the penumbral and umbral radii and the
/// Moon's own angular radius.
typedef EclipseShadow = ({double axis, double penumbra, double umbra, double moon});

/// How deep a lunar eclipse goes.
enum LunarEclipseKind {
  /// The Moon enters Earth's penumbra only.
  penumbral,

  /// Part of the Moon enters the umbra.
  partial,

  /// The whole Moon is inside the umbra at some instant.
  total;

  /// The name an event carries.
  String get eventName => switch (this) {
        penumbral => 'Penumbral Lunar Eclipse',
        partial => 'Partial Lunar Eclipse',
        total => 'Total Lunar Eclipse',
      };
}

/// One lunar eclipse with every contact. Local circumstances are not part of
/// it: the contact instants are the same for everyone on Earth.
class LunarEclipse {
  const LunarEclipse({
    required this.kind,
    required this.greatestUtc,
    required this.p1Utc,
    required this.p4Utc,
    this.u1Utc,
    this.u2Utc,
    this.u3Utc,
    this.u4Utc,
    required this.penumbralMagnitude,
    required this.umbralMagnitude,
  });

  final LunarEclipseKind kind;

  /// The instant the Moon's centre is closest to the axis of Earth's shadow.
  final DateTime greatestUtc;

  /// First and last contact of the Moon's limb with the penumbra.
  final DateTime p1Utc;
  final DateTime p4Utc;

  /// First and last contact of the Moon's limb with the umbra (partial and
  /// total eclipses).
  final DateTime? u1Utc;
  final DateTime? u4Utc;

  /// First and last internal contact with the umbra (total eclipses).
  final DateTime? u2Utc;
  final DateTime? u3Utc;

  /// The fraction of the Moon's diameter inside the penumbra and the umbra at
  /// greatest eclipse (the umbral one is negative for a penumbral eclipse).
  final double penumbralMagnitude;
  final double umbralMagnitude;

  /// The window an observer can look in: first to last contact with the umbra
  /// for an umbral eclipse, with the penumbra for a penumbral one (OQ-6).
  DateTime get windowStartUtc => u1Utc ?? p1Utc;
  DateTime get windowEndUtc => u4Utc ?? p4Utc;

  /// Every contact in order with its name, for the contacts this eclipse has.
  List<(String, DateTime)> get contacts => <(String, DateTime)>[
        ('P1', p1Utc),
        if (u1Utc != null) ('U1', u1Utc!),
        if (u2Utc != null) ('U2', u2Utc!),
        if (u3Utc != null) ('U3', u3Utc!),
        if (u4Utc != null) ('U4', u4Utc!),
        ('P4', p4Utc),
      ];
}

/// Lunar eclipses on the DE442s chain (D-02), under the convention the owner
/// chose (decision OQ-6, `19-OWNER-DECISIONS.md`): the NASA GSFC Five Millennium
/// Catalog of Lunar Eclipses (Espenak and Meeus), which enlarges Earth's
/// shadows by Danjon's method.
///
///     penumbral radius  Rp = 1.01 * Pm + Ss + Ps
///     umbral radius     Ru = 1.01 * Pm - Ss + Ps
///
/// `Pm` is the Moon's equatorial horizontal parallax, `Ss` the Sun's geocentric
/// semi-diameter and `Ps` the Sun's equatorial horizontal parallax, all
/// geocentric angles. The Moon's radius is [moonRadiusEarthRadii] Earth
/// equatorial radii. The catalogue does not publish a numeric Sun radius or
/// Earth radius; [earthEquatorialRadiusKm] and [sunRadiusKm] are the pinned
/// NAIF `pck00011.tpc` values (the generator reads them back from the
/// furnished kernel and requires them to match).
///
/// Contacts are tangencies of the Moon's limb: P1 and P4 externally with the
/// penumbra, U1 and U4 externally with the umbra, U2 and U3 internally with
/// the umbra. Greatest eclipse is the instant the Moon's centre is closest to
/// the shadow axis.
///
/// The shadow axis points away from the Sun's apparent geocentric direction,
/// light time and annual aberration (the aberration is the 20.5 arcsec the
/// shadow moves because Earth moves during the light's travel to the Moon;
/// leaving it out shifts every contact by about 38 s). The Moon is where it is
/// at the instant. Both come straight from the kernel through
/// `lightTimeCorrectedPosition` and `stellarAberration`; the angles do not
/// depend on the frame.
///
/// The event is bounded (a contact interval, not plus or minus 12 hours): its
/// viewing window is U1 to U4 for an umbral eclipse and P1 to P4 for a
/// penumbral one, its occurrence is the greatest eclipse, and the Moon is the
/// one target. Whether the Moon is up is the local rule's business
/// (`EclipseVisibilityRule`); the instants here are the same for everyone.
///
/// A full moon is found with the same scan as the Moon phases (every 6 hours),
/// greatest eclipse by golden-section search on the axis distance within 4
/// hours of it, and each contact by bisection on the margin between the axis
/// distance and the radii, all refined to 0.1 seconds. Reference:
/// docs/celestial-events.md, docs/data/events-eclipse-reference.json.
class LunarEclipseFinder implements EventFinder {
  const LunarEclipseFinder();

  /// Danjon's factor on the Moon's parallax (the catalogue's 1.01).
  static const double enlargement = 1.01;

  /// The Moon's radius in Earth equatorial radii (NASA/TP-2009-214173, 1.3).
  static const double moonRadiusEarthRadii = 0.2724880;

  /// Earth's equatorial radius in km (NAIF `pck00011.tpc`, BODY399_RADII).
  static const double earthEquatorialRadiusKm = 6378.1366;

  /// The Sun's radius in km (NAIF `pck00011.tpc`, BODY10_RADII).
  static const double sunRadiusKm = 695700;

  /// How far either side of a full moon the instant of greatest eclipse is
  /// searched; it lies within about an hour of it.
  static const Duration greatestSearchHalfWidth = Duration(hours: 4);

  /// How far either side of greatest eclipse a contact is searched. The longest
  /// penumbral phase is under 5 hours, so a contact is under 2.5 hours away.
  static const Duration contactSearchHalfWidth = Duration(hours: 6);

  @override
  Set<EventType> get types => const <EventType>{EventType.lunarEclipse};

  @override
  EventKind get kind => EventKind.bounded;

  /// An eclipse whose greatest instant is just outside the span can have its
  /// contact interval reach in: the longest half-width is under 2.5 hours.
  @override
  Duration get windowMargin => const Duration(hours: 3);

  /// The Moon's angular distance from the shadow axis, the two shadow radii
  /// and the Moon's angular radius at [utc], all in degrees.
  static EclipseShadow shadowAt(SpkType2 kernel, DateTime utc) {
    final DateTime instant = utc.toUtc();
    final double tdb = EphemerisTime.utcToTdbSeconds(instant, LeapSeconds.at(instant).offset);
    final List<double> moon = kernel.state(301, 399, tdb);
    final List<double> sunLightTime = lightTimeCorrectedPosition(
      kernel: kernel,
      target: 10,
      observer: 399,
      receptionTdbSeconds: tdb,
    ).j2000Km;
    final List<double> sun = stellarAberration(
      positionKm: sunLightTime,
      observerBarycentricVelocityKmPerSecond: kernel.state(399, 0, tdb).sublist(3, 6),
    );
    final double moonKm = _norm(moon);
    final double sunKm = _norm(sun);
    final double axis = _angleBetween(<double>[moon[0], moon[1], moon[2]], <double>[-sun[0], -sun[1], -sun[2]]);
    final double pm = math.asin(earthEquatorialRadiusKm / moonKm);
    final double ss = math.asin(sunRadiusKm / sunKm);
    final double ps = math.asin(earthEquatorialRadiusKm / sunKm);
    final double sm = math.asin(moonRadiusEarthRadii * earthEquatorialRadiusKm / moonKm);
    const double toDegrees = 180 / math.pi;
    return (
      axis: axis * toDegrees,
      penumbra: (enlargement * pm + ss + ps) * toDegrees,
      umbra: (enlargement * pm - ss + ps) * toDegrees,
      moon: sm * toDegrees,
    );
  }

  /// Every lunar eclipse whose greatest eclipse lies in `[startUtc, endUtc)`,
  /// in time order, with all its contacts.
  Future<List<LunarEclipse>> findEclipses(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    // Greatest eclipse is within an hour of the full moon; the margin keeps a
    // full moon just outside the span from being missed.
    const Duration margin = Duration(hours: 6);
    final List<(int, DateTime)> fullMoons = await findCrossings(
      quantity: (DateTime utc) => MoonPhaseFinder.elongationDegrees(kernel, utc),
      fromUtc: startUtc.subtract(margin),
      toUtc: endUtc.add(margin),
      step: MoonPhaseFinder.scanStep,
      targets: const <double>[180],
    );
    final List<LunarEclipse> found = <LunarEclipse>[];
    for (final (int _, DateTime fullMoon) in fullMoons) {
      final LunarEclipse? eclipse = _eclipseAround(kernel, fullMoon);
      if (eclipse == null) continue;
      if (eclipse.greatestUtc.isBefore(startUtc) || !eclipse.greatestUtc.isBefore(endUtc)) continue;
      found.add(eclipse);
      // Let the event loop run between full moons.
      await Future<void>.delayed(Duration.zero);
    }
    found.sort((LunarEclipse a, LunarEclipse b) => a.greatestUtc.compareTo(b.greatestUtc));
    return found;
  }

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async => <CelestialEvent>[
        for (final LunarEclipse eclipse in await findEclipses(kernel, startUtc, endUtc)) eventFor(eclipse),
      ];

  /// The one place a lunar eclipse event is built.
  static CelestialEvent eventFor(LunarEclipse eclipse) => CelestialEvent.bounded(
        id: 'lunar-eclipse-${eclipse.kind.name}-${eventIdInstant(eclipse.greatestUtc)}',
        type: EventType.lunarEclipse,
        name: eclipse.kind.eventName,
        occurrenceUtc: eclipse.greatestUtc,
        startUtc: eclipse.windowStartUtc,
        endUtc: eclipse.windowEndUtc,
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.moon)],
      );

  LunarEclipse? _eclipseAround(SpkType2 kernel, DateTime fullMoon) {
    double axisAt(DateTime utc) => shadowAt(kernel, utc).axis;
    final Extremum greatest = _orThrow(refineExtremum(
      quantity: axisAt,
      from: fullMoon.subtract(greatestSearchHalfWidth),
      to: fullMoon.add(greatestSearchHalfWidth),
      maximize: false,
    ));
    // The margin of each contact condition: negative while the Moon's limb is
    // inside the penumbra, inside the umbra, and (T) while it is wholly inside
    // the umbra.
    double penumbralMargin(DateTime utc) {
      final EclipseShadow s = shadowAt(kernel, utc);
      return s.axis - (s.penumbra + s.moon);
    }

    double umbralMargin(DateTime utc) {
      final EclipseShadow s = shadowAt(kernel, utc);
      return s.axis - (s.umbra + s.moon);
    }

    double totalMargin(DateTime utc) {
      final EclipseShadow s = shadowAt(kernel, utc);
      return s.axis - (s.umbra - s.moon);
    }

    final DateTime peak = greatest.time;
    if (penumbralMargin(peak) >= 0) return null;
    final DateTime p1 = _contact(penumbralMargin, peak, before: true);
    final DateTime p4 = _contact(penumbralMargin, peak, before: false);
    DateTime? u1;
    DateTime? u2;
    DateTime? u3;
    DateTime? u4;
    LunarEclipseKind kind = LunarEclipseKind.penumbral;
    if (umbralMargin(peak) < 0) {
      kind = LunarEclipseKind.partial;
      u1 = _contact(umbralMargin, peak, before: true);
      u4 = _contact(umbralMargin, peak, before: false);
      if (totalMargin(peak) < 0) {
        kind = LunarEclipseKind.total;
        u2 = _contact(totalMargin, peak, before: true);
        u3 = _contact(totalMargin, peak, before: false);
      }
    }
    final EclipseShadow s = shadowAt(kernel, peak);
    return LunarEclipse(
      kind: kind,
      greatestUtc: peak,
      p1Utc: p1,
      p4Utc: p4,
      u1Utc: u1,
      u2Utc: u2,
      u3Utc: u3,
      u4Utc: u4,
      penumbralMagnitude: (s.penumbra + s.moon - s.axis) / (2 * s.moon),
      umbralMagnitude: (s.umbra + s.moon - s.axis) / (2 * s.moon),
    );
  }

  /// The instant [margin] (negative at [peak]) turns positive, searched on one
  /// side of [peak].
  static DateTime _contact(double Function(DateTime) margin, DateTime peak, {required bool before}) {
    final DateTime outer = before ? peak.subtract(contactSearchHalfWidth) : peak.add(contactSearchHalfWidth);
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
        (ScanFailure failure) => throw EventFinderException(CalculationFailure(failure.message)),
        (T value) => value,
      );

  static double _norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);

  /// The angle between two vectors in radians, stable for small and large angles.
  static double _angleBetween(List<double> a, List<double> b) {
    final double cx = a[1] * b[2] - a[2] * b[1];
    final double cy = a[2] * b[0] - a[0] * b[2];
    final double cz = a[0] * b[1] - a[1] * b[0];
    final double dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return math.atan2(math.sqrt(cx * cx + cy * cy + cz * cz), dot);
  }
}
