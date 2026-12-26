import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/timezone_helper.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart' show availabilityOf;
import '../../data/repositories/fixed_sky_seed_inputs.dart';
import '../../domain/entities/celestial_object.dart';
import 'catalogue_recents_provider.dart';

// An object's rise and set depend on the observer, unlike its identity facts.
// They are the qualified typed day (D-01, D-02, D-05, D-06): standard events
// on the observer's local civil date, keyed by the object plus exactly the
// inputs the calculation reads (docs/runtime-contracts.md, "Current input"): a
// new place, zone, effective height or date is pending in the same frame, a
// same-key reload is quiet, and a late reply for a superseded key is
// rejected. A certified crossing, a confirmed absence, a confirmed whole day
// above or below the horizon and an indeterminate slot stay distinct, and so
// do an unsupported date, a verified-height requirement and a failure.

/// An object's typed day of events: the planet, Sun or Moon from
/// `dailyEvents`, a listed star with a catalogue record from
/// `fixedSkyDailyEvents` (its motion applied at every instant), and any other
/// stored right ascension and declination from `fixedDailyEvents`. The last two
/// use the standard event altitude of a point source (D-05: −34′). A slot is a certified crossing, a confirmed absence or
/// indeterminate; a slot never reads as an absence unless the day says so.
class ObjectEvents {
  const ObjectEvents(this.day);

  final AstronomyOutcome<DailyAstronomyEvents> day;

  /// The computed day, or null when it was not calculated.
  DailyAstronomyEvents? get computed => switch (day) {
        AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value) => value,
        _ => null,
      };

  /// The first certified rise, or null. Null is not an absence: read [day].
  DateTime? get rise => _first(computed?.rise);

  /// The first certified set, or null. Null is not an absence: read [day].
  DateTime? get set => _first(computed?.set);

  /// The day's highest geometric altitude, only from a complete day; null when
  /// it was not found inside the day.
  DateTime? get transit => computed != null && computed!.isComplete ? computed!.peakAltitudeUtc : null;

  /// Whether a new attempt can help: the day failed in a way that can recover,
  /// such as a kernel that could not be read (T-11-09). An unsupported date, a
  /// height requirement, an indeterminate slot and a calculation that would
  /// fail the same way again cannot.
  bool get recoverable => day is AstronomyFailure<DailyAstronomyEvents> && (day as AstronomyFailure<DailyAstronomyEvents>).recoverable;

  static DateTime? _first(AstronomyEventSlot? slot) =>
      slot is AstronomyEventCrossings && slot.crossings.isNotEmpty ? slot.crossings.first.utc : null;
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

/// The qualified boundary decides whether a new graph calculation can help.
bool canRetryCalculation(Object? error) =>
    error is AstroCalculationFailure && error.recoverable;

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

/// The catalogue inputs read by the event providers. A stable object ID alone
/// cannot distinguish a corrected position under the same ID.
final class ObjectEventsKey extends Equatable {
  const ObjectEventsKey(this.object);

  final CelestialObject object;

  @override
  List<Object?> get props => <Object?>[object.id, object.name, object.ra, object.dec];
}

/// An object's events' identity: the object, the place, its IANA zone, the
/// effective WGS84 height and its source, and the place's local calendar
/// date. A minute tick is not a new key; any of these is.
final ProviderFamily<ObserverInputKey?, ObjectEventsKey> objectEventsInputKeyProvider =
    Provider.family<ObserverInputKey?, ObjectEventsKey>((Ref ref, ObjectEventsKey objectKey) {
  final CelestialObject object = objectKey.object;
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  final bool body = _celestialBodyOf(object) != null;
  return ObserverInputKey.fromAstronomySite(site,
      model: body ? 'object-events-body-v2' : 'object-events-fixed-v2',
      effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
      instant: observerCivilDate(observer),
      identity: jsonEncode(<String?>[
        site.timeZoneId, object.id, object.name, object.ra?.toString(), object.dec?.toString(),
      ]));
});

/// The object's typed day for the current key, from the qualified observing
/// boundary. A planet, the Sun and the Moon use their own event altitudes; a
/// stored right ascension and declination is a point source. An object with
/// neither is unsupported (missing catalogue coordinates, never a calculation
/// outcome). An exception that escapes the boundary is a calculation failure
/// without Retry.
final FutureProviderFamily<CurrentInput<ObjectEvents>, ObjectEventsKey> objectEventsResultProvider =
    FutureProvider.family<CurrentInput<ObjectEvents>, ObjectEventsKey>((Ref ref, ObjectEventsKey objectKey) async {
  final CelestialObject object = objectKey.object;
  final ObserverInputKey? key = ref.watch(objectEventsInputKeyProvider(objectKey));
  // A day kept in memory for a past screen belongs to the object's Recents
  // slot: evicting the object drops it, and a result that finishes after the
  // eviction or a reopen under a new token is never kept.
  invalidateWhenEvicted(ref, object.id);
  final OwnershipGuard ownership = captureOwnership(ref, object.id);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  // The shared selection is awaited, not answered with empty events.
  if (key == null || observer == null || site == null) return const CurrentInput<ObjectEvents>.pending(null);
  final CelestialBody? body = _celestialBodyOf(object);
  if (body == null && !_hasFixedPosition(object)) {
    return CurrentInput<ObjectEvents>.failed(key, ObjectInputUnsupported(object.name), availability: Availability.missingCoverage);
  }
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  // The inputs are captured before the await: the result is checked against
  // exactly them, and it carries [key], so a reply for a superseded place,
  // zone, height or date is never shown under the current one.
  final DateTime instant = observer.selectedDate;
  final FixedSkyInput? record = body == null ? fixedSkySeedInput(object) : null;
  // An ephemeris without the fixed-sky companion serves the stored direction.
  final IFixedSkyObservingEphemeris? sky = switch (ephemeris) {
    final IFixedSkyObservingEphemeris companion => companion,
    _ => null,
  };
  AstronomyOutcome<DailyAstronomyEvents> day;
  try {
    if (body != null) {
      day = await ephemeris.dailyEvents(body: body, instant: instant, site: site);
    } else if (record != null && sky != null) {
      day = await sky.fixedSkyDailyEvents(input: record, instant: instant, site: site);
    } else {
      day = await ephemeris.fixedDailyEvents(ra: object.ra!, dec: object.dec!, instant: instant, site: site);
    }
  } on Object catch (error) {
    day = AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
  }
  if (objectDayMismatch(day, site: site, instant: instant, fixed: body == null) case final String why) {
    day = AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation,
        recoverable: false, cause: StateError(why));
  }
  if (!ownership.stillCurrent) return const CurrentInput<ObjectEvents>.pending(null);
  final Availability availability = switch (day) {
    AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value) =>
      value.isComplete ? Availability.available : Availability.partial,
    _ => availabilityOf(day),
  };
  return CurrentInput<ObjectEvents>.ready(key, ObjectEvents(day), availability: availability);
});

/// Why a computed [day] cannot be shown for the inputs it was asked for, or
/// null when it can (D-01, T-11-10): the day must be the observer-local civil
/// day holding [instant], calculated for exactly [site], and for the kind of
/// target asked for (a stored sky direction when [fixed], a body otherwise).
/// A mismatch is a calculation failure without Retry, never a shown time.
String? objectDayMismatch(AstronomyOutcome<DailyAstronomyEvents> day,
    {required AstronomyObserverSite site, required DateTime instant, required bool fixed}) {
  if (day is! AstronomyComputed<DailyAstronomyEvents>) return null;
  final DailyAstronomyEvents value = day.value;
  final DateTime at = instant.toUtc();
  if (at.isBefore(value.startUtc) || !at.isBefore(value.endUtc)) return 'The day does not hold the selected date.';
  if (day.provenance.site != site) return 'The day was calculated for another site.';
  final bool fixedTarget = day.provenance.targetIdentity == AstronomyTargetIdentity.fixedDirection;
  if (fixedTarget != fixed) return 'The day was calculated for another kind of target.';
  return null;
}

/// The keyed projection screens read: pending for any key but the current one.
final ProviderFamily<CurrentInput<ObjectEvents>, ObjectEventsKey> objectEventsStateProvider =
    Provider.family<CurrentInput<ObjectEvents>, ObjectEventsKey>((Ref ref, ObjectEventsKey objectKey) =>
        settledForKey(ref.watch(objectEventsResultProvider(objectKey)), ref.watch(objectEventsInputKeyProvider(objectKey))));

/// Maps only planets, the Sun and the Moon to a [CelestialBody]. Listed stars use
/// their catalogue record; deep-sky objects and constellations use their stored
/// right ascension and declination.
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
