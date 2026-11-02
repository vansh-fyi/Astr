import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/timezone_helper.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart';
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/graph_point.dart';

// An object's rise, set and transit depend on the observer, unlike its
// identity facts. Each is keyed by the object plus exactly the inputs its
// calculation reads (docs/runtime-contracts.md, "Current input"): a new place
// or date is pending in the same frame, a same-key reload is quiet, and a late
// reply for a superseded key is rejected. The engine interface still reports a
// missing event as null, so a null time means "not determined" here, never
// "does not occur"; typed events are Phase 11.

/// Rise, set and transit as the legacy interface reports them. A null time is
/// unknown: the interface cannot tell an event that does not occur from one it
/// did not determine, so nothing here may present it as "never rises" or
/// "never sets".
class ObjectEvents extends Equatable {
  const ObjectEvents({this.rise, this.set, this.transit});

  final DateTime? rise;
  final DateTime? set;
  final DateTime? transit;

  bool get hasAnyTime => rise != null || set != null || transit != null;

  @override
  List<Object?> get props => <Object?>[rise, set, transit];
}

/// The object carries nothing the engine can place on the sky (no ephemeris
/// body and no right ascension and declination). The reason is stated plainly;
/// nothing here claims the object is supported, and Retry cannot help.
class ObjectInputUnsupported implements Exception {
  const ObjectInputUnsupported(this.objectName);

  final String objectName;

  @override
  String toString() => '$objectName has no sky position, so it cannot be placed in the sky.';
}

/// The object itself could not be loaded, so nothing can be calculated for it.
class ObjectInputMissing implements Exception {
  const ObjectInputMissing();

  @override
  String toString() => 'The object could not be loaded.';
}

/// Whether Retry can help after [error]: a thrown calculation failure may
/// recover; an unsupported object, a missing object and a night that does not
/// exist are answers, not outages.
bool canRetryCalculation(Object? error) =>
    error != null && error is! ObjectInputUnsupported && error is! ObjectInputMissing && error is! NoObservingNight;

/// The place's UTC offset as a label: `UTC+5:30`, `UTC-5`, `UTC+0`.
String formatUtcOffset(Duration offset) => 'UTC${TimezoneHelper.formatOffset(offset)}';

/// The selected place's UTC offset on the selected date (so daylight saving
/// counts), or null while the selection is unresolved. It is never the
/// phone's offset: that would label an unresolved place as if it were observed.
final Provider<String?> locationOffsetLabelProvider = Provider<String?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  try {
    return formatUtcOffset(observerTime(observer.location, observer.selectedDate).timeZoneOffset);
  } on Object {
    return null;
  }
});

/// A clock time such as `06:30`, in the observed place's time zone.
String observerClock(GeoLocation location, DateTime instant) {
  final DateTime t = observerTime(location, instant);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

bool _hasFixedPosition(CelestialObject object) => object.ra != null && object.dec != null;

/// An object's events' identity: the object, the place and the date the
/// calculation reads. A solar-system body's events follow the place's local
/// calendar date; a fixed object's follow the observing night's frame.
final ProviderFamily<ObserverInputKey?, CelestialObject> objectEventsInputKeyProvider =
    Provider.family<ObserverInputKey?, CelestialObject>((Ref ref, CelestialObject object) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final bool body = _celestialBodyOf(object) != null;
  return ObserverInputKey.fromContext(
    observer,
    model: body ? 'object-events-body-v1' : 'object-events-fixed-v1',
    instant: body ? observerCivilDate(observer) : observingFrameDate(observer),
    identity: object.id,
  );
});

/// The object's events for the current key. A thrown failure is a failure, an
/// object without a sky position is unsupported, and a null time inside a
/// result is unknown.
final FutureProviderFamily<CurrentInput<ObjectEvents>, CelestialObject> objectEventsResultProvider =
    FutureProvider.family<CurrentInput<ObjectEvents>, CelestialObject>((Ref ref, CelestialObject object) async {
  final ObserverInputKey? key = ref.watch(objectEventsInputKeyProvider(object));
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  // The shared selection is awaited, not answered with empty events.
  if (key == null || observer == null) return const CurrentInput<ObjectEvents>.pending(null);
  final CelestialBody? body = _celestialBodyOf(object);
  if (body == null && !_hasFixedPosition(object)) {
    return CurrentInput<ObjectEvents>.failed(key, ObjectInputUnsupported(object.name), availability: Availability.missingCoverage);
  }
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  try {
    final ObjectEvents events = body != null
        ? await _bodyEvents(ephemeris, body, observer)
        : await _fixedObjectEvents(ephemeris, object, observer);
    return CurrentInput<ObjectEvents>.ready(key, events, availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<ObjectEvents>.failed(key, error, availability: Availability.unavailable);
  }
});

/// The keyed projection screens read: pending for any key but the current one.
final ProviderFamily<CurrentInput<ObjectEvents>, CelestialObject> objectEventsStateProvider =
    Provider.family<CurrentInput<ObjectEvents>, CelestialObject>((Ref ref, CelestialObject object) =>
        settledForKey(ref.watch(objectEventsResultProvider(object)), ref.watch(objectEventsInputKeyProvider(object))));

/// Planets, the Sun and the Moon come from the observing engine.
Future<ObjectEvents> _bodyEvents(IObservingEphemeris ephemeris, CelestialBody body, AstrContext observer) async {
  final Map<String, DateTime?> events = await ephemeris.calculateRiseSetTransit(
    body: body,
    date: observer.selectedDate,
    lat: observer.location.latitude,
    long: observer.location.longitude,
  );
  return ObjectEvents(rise: events['rise'], set: events['set'], transit: events['transit']);
}

/// Stars, deep-sky objects and constellations use the trajectory-based path,
/// consistent with the visibility graph. Circumpolar and never-rising objects
/// keep the legacy nulls: they are unknown here, not a claim.
Future<ObjectEvents> _fixedObjectEvents(IObservingEphemeris ephemeris, CelestialObject object, AstrContext observer) async {
  // The night window (sunset to sunrise).
  final ObservingNight night = await ephemeris.getObservingNight(
    instant: observer.selectedDate,
    lat: observer.location.latitude,
    long: observer.location.longitude,
  );
  // Without a night (polar day), events are reported for the civil frame.
  final (DateTime nightStart, DateTime nightEnd) = switch (night) {
    NightInterval(:final DateTime start, :final DateTime end) => (start, end),
    NoNight(:final DateTime frameStart, :final DateTime frameEnd) => (frameStart, frameEnd),
  };

  // Scan from 12 hours before sunset, so rise and set events of objects that
  // are already up are captured (about 24 hours in all).
  final DateTime scanStart = nightStart.subtract(const Duration(hours: 12));
  final List<GraphPoint> trajectory = await ephemeris.calculateFixedObjectTrajectory(
    ra: object.ra!,
    dec: object.dec!,
    startTime: scanStart,
    lat: observer.location.latitude,
    long: observer.location.longitude,
    duration: const Duration(hours: 24),
  );
  // No points is a calculation that did not happen, not an object that never rises.
  if (trajectory.isEmpty) throw StateError('The trajectory for ${object.name} has no points.');

  final double minAlt = trajectory.map((GraphPoint p) => p.value).reduce((double a, double b) => a < b ? a : b);
  final double maxAlt = trajectory.map((GraphPoint p) => p.value).reduce((double a, double b) => a > b ? a : b);

  // Highest point inside the night window only.
  DateTime? nightTransit() {
    DateTime? transit;
    double maxNightAlt = -90;
    for (final GraphPoint point in trajectory) {
      if (point.time.isAfter(nightStart) && point.time.isBefore(nightEnd) && point.value > maxNightAlt) {
        maxNightAlt = point.value;
        transit = point.time;
      }
    }
    return transit;
  }

  // Circumpolar: never sets, transit only. Never rises: no events at all.
  if (minAlt > 0) return ObjectEvents(transit: nightTransit());
  if (maxAlt < 0) return const ObjectEvents();

  final List<DateTime> riseEvents = <DateTime>[];
  final List<DateTime> setEvents = <DateTime>[];
  for (int i = 1; i < trajectory.length; i++) {
    final GraphPoint prev = trajectory[i - 1];
    final GraphPoint curr = trajectory[i];
    // Rise: altitude crosses from at-or-below 0 to above 0.
    if (prev.value <= 0 && curr.value > 0) {
      final double fraction = -prev.value / (curr.value - prev.value);
      riseEvents.add(prev.time.add(Duration(
        milliseconds: (fraction * curr.time.difference(prev.time).inMilliseconds).round(),
      )));
    }
    // Set: altitude crosses from above 0 to at-or-below 0.
    if (prev.value > 0 && curr.value <= 0) {
      final double fraction = prev.value / (prev.value - curr.value);
      setEvents.add(prev.time.add(Duration(
        milliseconds: (fraction * curr.time.difference(prev.time).inMilliseconds).round(),
      )));
    }
  }

  // Is the object up at sunset (the start of the night window)?
  bool visibleAtSunset = false;
  for (final GraphPoint point in trajectory) {
    if (point.time.difference(nightStart).inMinutes.abs() < 20) {
      visibleAtSunset = point.value > 0;
      break;
    }
  }

  // Not up at sunset: the first rise after it. Already up: the most recent
  // rise before it.
  DateTime? riseTime;
  if (!visibleAtSunset) {
    for (final DateTime rise in riseEvents) {
      if (rise.isAfter(nightStart) || rise.isAtSameMomentAs(nightStart)) {
        riseTime = rise;
        break;
      }
    }
  } else {
    for (final DateTime rise in riseEvents.reversed) {
      if (rise.isBefore(nightStart)) {
        riseTime = rise;
        break;
      }
    }
  }

  // The first set after sunset.
  DateTime? setTime;
  for (final DateTime set in setEvents) {
    if (set.isAfter(nightStart)) {
      setTime = set;
      break;
    }
  }

  return ObjectEvents(rise: riseTime, set: setTime, transit: nightTransit());
}

/// Maps only planets, the Sun and the Moon to a [CelestialBody]. Stars, deep-sky
/// objects and constellations use the trajectory-based calculation instead.
CelestialBody? _celestialBodyOf(CelestialObject object) {
  switch (object.name.toLowerCase()) {
    case 'sun':
      return CelestialBody.sun;
    case 'moon':
      return CelestialBody.moon;
    case 'mercury':
      return CelestialBody.mercury;
    case 'venus':
      return CelestialBody.venus;
    case 'mars':
      return CelestialBody.mars;
    case 'jupiter':
      return CelestialBody.jupiter;
    case 'saturn':
      return CelestialBody.saturn;
    case 'uranus':
      return CelestialBody.uranus;
    case 'neptune':
      return CelestialBody.neptune;
    case 'pluto':
      return CelestialBody.pluto;
    default:
      return null;
  }
}
