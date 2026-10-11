import 'dart:math' as math;

/// Rise and set definitions and search, on geometric topocentric altitude.
/// Event definitions follow common almanac practice and are a proposal for
/// owner review (docs/astronomy-replacement.md, Events and refraction).

/// Standard horizon refraction, 34 arcminutes, as in almanac rise/set times.
const double horizonRefractionDegrees = 34 / 60;

/// Mean solar semidiameter used for the Sun's standard altitude, 16 arcmin.
const double solarSemidiameterDegrees = 16 / 60;

/// Mean lunar radius, km (IAU).
const double moonRadiusKm = 1737.4;

/// Geometric centre altitude at which the Sun's upper limb meets the
/// refracted horizon: -0.8333 degrees.
const double sunEventAltitudeDegrees = -(horizonRefractionDegrees + solarSemidiameterDegrees);

/// Geometric centre altitude at which a point source (planet, star) rises or
/// sets: -34 arcminutes.
const double pointEventAltitudeDegrees = -horizonRefractionDegrees;

/// Geometric topocentric centre altitude at which the Moon's upper limb meets
/// the refracted horizon, for its topocentric [distanceKm].
double moonEventAltitudeDegrees(double distanceKm) {
  if (!distanceKm.isFinite || distanceKm <= moonRadiusKm) {
    throw ArgumentError.value(distanceKm, 'distanceKm');
  }
  return -(horizonRefractionDegrees + math.asin(moonRadiusKm / distanceKm) * 180 / math.pi);
}

/// Atmospheric refraction for display, arcminutes, from the geometric
/// altitude (Saemundsson 1986, standard 1010 hPa and 10 C). Not used for the
/// standard event altitudes above, which use the fixed 34 arcminutes.
double refractionArcminutes(double geometricAltitudeDegrees) {
  final double h = geometricAltitudeDegrees.clamp(-1.0, 90.0);
  final double r = 1.02 / math.tan((h + 10.3 / (h + 5.11)) * math.pi / 180);
  return math.max(0, r);
}

enum HorizonEventKind { rise, set }

class HorizonEvent {
  const HorizonEvent(this.kind, this.utc);

  final HorizonEventKind kind;
  final DateTime utc;
}

/// Events in a window, or why there are none: the body stays above or below
/// the event altitude throughout. Never a null that hides the difference.
sealed class HorizonEvents {
  const HorizonEvents();
}

final class EventsFound extends HorizonEvents {
  const EventsFound(this.events);

  /// In time order.
  final List<HorizonEvent> events;
}

final class AlwaysAbove extends HorizonEvents {
  const AlwaysAbove();
}

final class AlwaysBelow extends HorizonEvents {
  const AlwaysBelow();
}

/// Crossings of [eventAltitude] by [altitudeAt] in `[start, end]`. [eventAltitude]
/// may vary with time (the Moon's depends on its distance). Sampled every
/// [step], then each bracket is bisected to [precision]. A crossing shorter
/// than [step] can be missed; the caller chooses a step below the shortest
/// interval it must resolve.
HorizonEvents findHorizonEvents({
  required double Function(DateTime utc) altitudeAt,
  required double Function(DateTime utc) eventAltitude,
  required DateTime start,
  required DateTime end,
  Duration step = const Duration(minutes: 10),
  Duration precision = const Duration(milliseconds: 100),
}) {
  if (!start.isUtc || !end.isUtc || !end.isAfter(start) || step <= Duration.zero || precision <= Duration.zero) {
    throw ArgumentError('Expected a UTC window and positive step and precision');
  }
  double f(DateTime t) => altitudeAt(t) - eventAltitude(t);
  final List<HorizonEvent> events = <HorizonEvent>[];
  DateTime a = start;
  double fa = f(a);
  final double first = fa;
  while (a.isBefore(end)) {
    DateTime b = a.add(step);
    if (b.isAfter(end)) b = end;
    final double fb = f(b);
    if ((fa < 0) != (fb < 0)) {
      DateTime lo = a;
      DateTime hi = b;
      double flo = fa;
      while (hi.difference(lo) > precision) {
        final DateTime mid = lo.add(Duration(microseconds: hi.difference(lo).inMicroseconds ~/ 2));
        final double fm = f(mid);
        if ((flo < 0) == (fm < 0)) {
          lo = mid;
          flo = fm;
        } else {
          hi = mid;
        }
      }
      final DateTime at = lo.add(Duration(microseconds: hi.difference(lo).inMicroseconds ~/ 2));
      events.add(HorizonEvent(fa < 0 ? HorizonEventKind.rise : HorizonEventKind.set, at));
    }
    a = b;
    fa = fb;
  }
  if (events.isNotEmpty) return EventsFound(List<HorizonEvent>.unmodifiable(events));
  return first >= 0 ? const AlwaysAbove() : const AlwaysBelow();
}
