// What an object's detail page settles after its identity, one section at a
// time, for the selected observer (docs/runtime-contracts.md, "Catalogue object
// detail, as built (18-10)"). Each section is a [CurrentInput] keyed by exactly
// the inputs its calculation reads, so a new place, height or date is pending in
// the same frame, a same-key refresh is quiet, and a reply for a superseded key
// is never shown under the current one. One section failing never hides another.
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/repositories/fixed_sky_seed_inputs.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_object.dart';
import 'catalogue_recents_provider.dart';
import 'package:flutter/foundation.dart' show immutable;
import '../../../dashboard/presentation/providers/home_facts_provider.dart' show observerCivilDate;
import '../../../dashboard/presentation/providers/night_window_provider.dart' show availabilityOf;
import 'package:timezone/timezone.dart' as tz;
import '../../data/repositories/horizons_ephemeris.dart';
import '../../data/repositories/orbit_provider_transport.dart';
import '../../data/repositories/orbit_solution_repository.dart' show OrbitProviderClients;
import '../../data/repositories/sbdb_orbit_client.dart' show SbdbTarget;
import '../../data/services/catalogue_observing_impl.dart' show CatalogueDeviceObserving;
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import 'catalogue_observing_provider.dart' show catalogueObservingProvider, orbitProviderClientsProvider;
import 'catalogue_search_provider.dart' show catalogueSearchProviderRegistryProvider;
import 'rise_set_provider.dart';

/// Why an object has no position, in the one pill a page shows (UI-SPEC
/// "Per-family position behaviour"). The words are the ones under the cells.
enum CataloguePositionLimit {
  /// An artificial satellite other than the station: no element-age limit is
  /// measured for it, so nothing is computed (D-09).
  orbitNotVerified('Orbit accuracy not yet verified'),

  /// A comet or asteroid whose orbit this device does not hold.
  orbitNotLoaded('Orbit data not loaded'),

  /// An identity this device noted that carries no stored direction.
  noDirection('Direction not held'),

  /// A moon of another planet: the parent is never substituted (Phase 16, D-01).
  moon('Position not supported for moons'),

  /// The date is outside the verified Earth-rotation and kernel range.
  dateNotSupported('Date not supported'),

  /// The calculation needs a verified WGS84 height for this place.
  needsHeight('Needs verified height'),

  /// The orbit solution is too far from this date for two-body motion to be trusted.
  orbitOutsideDates('Orbit not valid for this date'),

  /// The source rates the orbit too poorly determined to place the object.
  orbitUncertain('Orbit not known well enough'),

  /// A close approach to the Sun, the Earth or Jupiter that two-body motion cannot follow.
  orbitOutsideModel('Too close to the Sun or a planet to predict'),

  /// The calculation failed.
  unavailable('Calculation unavailable');

  const CataloguePositionLimit(this.pill);

  /// The one pill the page shows for this limit.
  final String pill;

  /// The limit of an identity that has no object to compute from, by family.
  static CataloguePositionLimit forIdentity(ObjectFamily family, {String? subtype}) {
    if (subtype == 'naturalSatellite') return moon;
    return switch (family) {
      ObjectFamily.artificialSatellite => orbitNotVerified,
      ObjectFamily.smallBody => orbitNotLoaded,
      ObjectFamily.star || ObjectFamily.deepSky || ObjectFamily.solarSystem || ObjectFamily.constellation => noDirection,
    };
  }
}

/// A sky position: geometric altitude and azimuth (from north through east) at
/// one instant. It says nothing about visibility.
final class CatalogueObjectPosition {
  const CatalogueObjectPosition({required this.instantUtc, required this.altitudeDegrees, required this.azimuthDegrees});

  final DateTime instantUtc;
  final double altitudeDegrees;
  final double azimuthDegrees;
}

/// The error a position section carries when it has none: the one limit that
/// explains it.
final class CataloguePositionRefused implements Exception {
  const CataloguePositionRefused(this.limit);

  final CataloguePositionLimit limit;

  @override
  String toString() => limit.pill;
}

/// What the guidance section knows. The naked-eye verdict itself is computed by
/// `catalogueVisibilityProvider` (plan 18-12) from the same position and the
/// object's brightness, and the detail screen reads that result; this state only
/// says whether a position and a brightness are known.
enum CatalogueGuidanceState {
  /// An input is still being settled.
  loading,

  /// There is no position, so there is nothing to say; the page's one pill
  /// is the position's.
  noPosition,

  /// The brightness is unknown, so no naked-eye verdict can be given (D-13).
  brightnessUnknown,

  /// A position and a brightness are both known, so a verdict can be read from
  /// the shared visibility result.
  verdictPending,
}

/// The guidance section: its state and, for [CatalogueGuidanceState.noPosition],
/// the limit that explains it.
final class CatalogueGuidanceSection {
  const CatalogueGuidanceSection(this.state, {this.limit});

  final CatalogueGuidanceState state;
  final CataloguePositionLimit? limit;
}

/// A limit that asking again cannot lift: an identity that has no direction, an
/// orbit that is not verified, a moon.
const InputLimit _kNotRetryable = InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false);

/// The three sections of one object's detail page.
final class CatalogueDetailSections {
  const CatalogueDetailSections({required this.position, required this.events, required this.guidance});

  /// A page with no object to compute from: nothing is pending, nothing is
  /// asked, and the identity's family gives the one limit.
  factory CatalogueDetailSections.identityOnly(CataloguePositionLimit limit) => CatalogueDetailSections(
        position: CurrentInput<CatalogueObjectPosition>.failed(null, CataloguePositionRefused(limit),
            availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]),
        events: CurrentInput<ObjectEvents>.failed(null, ObjectInputUnsupported(limit.pill),
            availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]),
        guidance: CatalogueGuidanceSection(CatalogueGuidanceState.noPosition, limit: limit),
      );

  final CurrentInput<CatalogueObjectPosition> position;
  final CurrentInput<ObjectEvents> events;
  final CatalogueGuidanceSection guidance;

  /// The one pill the page shows for a missing position, or null.
  CataloguePositionLimit? get limit {
    final Object? error = position.error;
    return error is CataloguePositionRefused ? error.limit : null;
  }
}

/// How often a live position is quietly calculated again. The detail screen
/// owns the timer (it is cancelled with the route), and the refresh is the same
/// key, so the value shown stays until the new one arrives.
const Duration kLivePositionRefresh = Duration(seconds: 30);

bool _fixed(CelestialObject object) => object.ra != null && object.dec != null;

CelestialBody? _bodyOf(CelestialObject object) => switch (object.name.toLowerCase()) {
      'sun' => CelestialBody.sun,
      'moon' => CelestialBody.moon,
      'mercury' => CelestialBody.mercury,
      'venus' => CelestialBody.venus,
      'mars' => CelestialBody.mars,
      'jupiter' => CelestialBody.jupiter,
      'saturn' => CelestialBody.saturn,
      'uranus' => CelestialBody.uranus,
      'neptune' => CelestialBody.neptune,
      'pluto' => CelestialBody.pluto,
      _ => null,
    };

/// What the detail position and sections read of an object. [CelestialObject]
/// keeps its equality by id, which the whole app relies on, so a provider family
/// keyed on the object itself would answer an object reloaded under the same id
/// with another position, brightness or name from the first object's result.
/// This key is equal exactly when every field the providers read is equal: the
/// id, type, name, magnitude, right ascension, declination and the solar-system
/// marker ([CelestialObject.ephemerisId]). The icon path is not read, so it is
/// not part of the key.
final class CatalogueObjectKey extends Equatable {
  const CatalogueObjectKey(this.object);

  /// The object the providers read; the other fields of this key are its.
  final CelestialObject object;

  @override
  List<Object?> get props => <Object?>[
        object.id,
        object.type,
        object.name,
        object.magnitude,
        object.ra,
        object.dec,
        object.ephemerisId,
      ];
}

/// The instant the position is asked at: the live clock, or the selected
/// instant when the person chose another time or date.
final Provider<DateTime Function()> cataloguePositionClockProvider =
    Provider<DateTime Function()>((Ref ref) => ref.watch(observerClockProvider));

/// The position's identity: the object, the place, its IANA zone, the effective
/// WGS84 height and its source, and the selected instant. A live position has
/// no instant in its key, so the quiet refresh of every half minute is the same
/// key; a chosen time or date is one.
final ProviderFamily<ObserverInputKey?, CatalogueObjectKey> catalogueObjectPositionInputKeyProvider =
    Provider.family<ObserverInputKey?, CatalogueObjectKey>((Ref ref, CatalogueObjectKey objectKey) {
  final CelestialObject object = objectKey.object;
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  final bool body = _bodyOf(object) != null;
  return ObserverInputKey.fromAstronomySite(site,
      model: body ? 'object-position-body-v1' : 'object-position-fixed-v1',
      effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
      instant: observer.isCurrentTime ? null : observer.selectedDate,
      identity: '${site.timeZoneId}|${object.id}|${observer.isCurrentTime ? 'live' : 'selected'}');
});

/// The object's geometric altitude and azimuth for the current key, from the
/// qualified boundary: a planet, the Sun or the Moon from the engine, a listed
/// star from its catalogue record with its motion, and any other stored right
/// ascension and declination as a fixed direction. An object with neither is
/// refused with the limit that says so.
final FutureProviderFamily<CurrentInput<CatalogueObjectPosition>, CatalogueObjectKey>
    catalogueObjectPositionResultProvider =
    FutureProvider.family<CurrentInput<CatalogueObjectPosition>, CatalogueObjectKey>((Ref ref, CatalogueObjectKey objectKey) async {
  final CelestialObject object = objectKey.object;
  final ObserverInputKey? key = ref.watch(catalogueObjectPositionInputKeyProvider(objectKey));
  invalidateWhenEvicted(ref, object.id);
  final OwnershipGuard ownership = captureOwnership(ref, object.id);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || observer == null || site == null) return const CurrentInput<CatalogueObjectPosition>.pending(null);
  final CelestialBody? body = _bodyOf(object);
  if (body == null && !_fixed(object)) {
    // A man-made satellite has an orbit, not a stored direction: its limit is the orbit's, as for the station.
    final CataloguePositionLimit limit = object.type == CelestialType.satellite && object.ephemerisId == null
        ? CataloguePositionLimit.orbitNotVerified
        : CataloguePositionLimit.noDirection;
    return CurrentInput<CatalogueObjectPosition>.failed(
        key, CataloguePositionRefused(limit),
        availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]);
  }
  final DateTime instant = observer.isCurrentTime ? ref.read(cataloguePositionClockProvider)() : observer.selectedDate;
  CurrentInput<CatalogueObjectPosition> answer;
  try {
    answer = await _position(ref, object, body, key: key, site: site, instant: instant);
  } on Object catch (error) {
    answer = _failed(key, AstronomyFailure<CatalogueObjectPosition>(AstronomyFailureKind.calculation, recoverable: false, cause: error));
  }
  if (!ownership.stillCurrent) return const CurrentInput<CatalogueObjectPosition>.pending(null);
  return answer;
});

Future<CurrentInput<CatalogueObjectPosition>> _position(
  Ref ref,
  CelestialObject object,
  CelestialBody? body, {
  required ObserverInputKey key,
  required AstronomyObserverSite site,
  required DateTime instant,
}) async {
  CatalogueObjectPosition ready(DateTime utc, double altitude, double azimuth) => CatalogueObjectPosition(
      instantUtc: utc.toUtc(), altitudeDegrees: altitude, azimuthDegrees: azimuth);
  if (body != null) {
    final Either<Failure, CelestialPosition> result =
        await ref.read(qualifiedAstroEngineProvider).getPositionForSite(body: body, time: instant, site: site);
    return result.fold(
      (Failure failure) => _fromFailure(key, failure),
      (CelestialPosition p) => CurrentInput<CatalogueObjectPosition>.ready(key, ready(p.time, p.altitude, p.azimuth),
          availability: Availability.available),
    );
  }
  final FixedSkyInput? record = fixedSkySeedInput(object);
  final IQualifiedObservingEphemeris ephemeris = ref.read(qualifiedObservingEphemerisProvider);
  if (record != null && ephemeris is IFixedSkyObservingEphemeris) {
    final AstronomyOutcome<AstronomySkyPosition> outcome =
        await (ephemeris as IFixedSkyObservingEphemeris).fixedSkyPosition(input: record, instant: instant, site: site);
    return switch (outcome) {
      AstronomyComputed<AstronomySkyPosition>(:final AstronomySkyPosition value) => CurrentInput<CatalogueObjectPosition>.ready(
          key, ready(value.utc, value.altitudeDegrees, value.azimuthDegrees),
          availability: Availability.available),
      _ => _failed(key, outcome),
    };
  }
  final Either<Failure, CelestialPosition> result = await ref.read(qualifiedAstroEngineProvider).getDeepSkyPositionForSite(
      ra: object.ra!, dec: object.dec!, name: object.name, time: instant, site: site);
  return result.fold(
    (Failure failure) => _fromFailure(key, failure),
    (CelestialPosition p) => CurrentInput<CatalogueObjectPosition>.ready(key, ready(p.time, p.altitude, p.azimuth),
        availability: Availability.available),
  );
}

CurrentInput<CatalogueObjectPosition> _dateUnsupported(ObserverInputKey key) => CurrentInput<CatalogueObjectPosition>.failed(
    key, const CataloguePositionRefused(CataloguePositionLimit.dateNotSupported),
    availability: Availability.missingCoverage,
    limits: const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false)]);

CurrentInput<CatalogueObjectPosition> _heightRequired(ObserverInputKey key) => CurrentInput<CatalogueObjectPosition>.failed(
    key, const CataloguePositionRefused(CataloguePositionLimit.needsHeight),
    availability: Availability.missingCoverage,
    limits: const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.heightRequired, retryable: false)]);

CurrentInput<CatalogueObjectPosition> _fromFailure(ObserverInputKey key, Failure failure) => switch (failure) {
      AstroDateUnsupportedFailure() => _dateUnsupported(key),
      AstroVerifiedHeightRequiredFailure() => _heightRequired(key),
      AstroCalculationFailure(:final bool recoverable) => _unavailable(key, recoverable: recoverable),
      _ => _unavailable(key, recoverable: false),
    };

CurrentInput<CatalogueObjectPosition> _failed(ObserverInputKey key, AstronomyOutcome<Object?> outcome) => switch (outcome) {
      AstronomyDateUnsupported<Object?>() => _dateUnsupported(key),
      AstronomyVerifiedHeightRequired<Object?>() => _heightRequired(key),
      AstronomyFailure<Object?>(:final bool recoverable) => _unavailable(key, recoverable: recoverable),
      AstronomyComputed<Object?>() => _unavailable(key, recoverable: false),
    };

CurrentInput<CatalogueObjectPosition> _unavailable(ObserverInputKey key, {required bool recoverable}) =>
    CurrentInput<CatalogueObjectPosition>.failed(key, const CataloguePositionRefused(CataloguePositionLimit.unavailable),
        availability: Availability.unavailable,
        limits: <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: recoverable)]);

/// The keyed projection screens read: pending for any key but the current one.
final ProviderFamily<CurrentInput<CatalogueObjectPosition>, CatalogueObjectKey> catalogueObjectPositionStateProvider =
    Provider.family<CurrentInput<CatalogueObjectPosition>, CatalogueObjectKey>((Ref ref, CatalogueObjectKey objectKey) =>
        settledForKey(ref.watch(catalogueObjectPositionResultProvider(objectKey)),
            ref.watch(catalogueObjectPositionInputKeyProvider(objectKey))));

/// One local Retry: the same key's position is calculated again, and only it.
/// A press while it reloads does nothing.
void retryCataloguePosition(WidgetRef ref, CelestialObject object) {
  final CatalogueObjectKey key = CatalogueObjectKey(object);
  if (ref.read(catalogueObjectPositionResultProvider(key)).isLoading) return;
  ref.invalidate(catalogueObjectPositionResultProvider(key));
}

/// The guidance section from what the other sections settled. It is derived,
/// not asked: the same position the page shows, and the object's own
/// magnitude.
CatalogueGuidanceSection catalogueGuidanceFor(
  CurrentInput<CatalogueObjectPosition> position, {
  required double? magnitude,
}) {
  if (position.isLoading) return const CatalogueGuidanceSection(CatalogueGuidanceState.loading);
  final Object? error = position.error;
  if (position.value == null) {
    return CatalogueGuidanceSection(CatalogueGuidanceState.noPosition,
        limit: error is CataloguePositionRefused ? error.limit : CataloguePositionLimit.unavailable);
  }
  if (magnitude == null) return const CatalogueGuidanceSection(CatalogueGuidanceState.brightnessUnknown);
  return const CatalogueGuidanceSection(CatalogueGuidanceState.verdictPending);
}

/// The sections of an object's detail page for the current observer.
///
/// Position and guidance use [CatalogueObjectKey]. The typed event day uses
/// [ObjectEventsKey] for the catalogue inputs read by the event calculation.
final ProviderFamily<CatalogueDetailSections, CatalogueObjectKey> catalogueDetailSectionsProvider =
    Provider.family<CatalogueDetailSections, CatalogueObjectKey>((Ref ref, CatalogueObjectKey objectKey) {
  final CelestialObject object = objectKey.object;
  final CurrentInput<CatalogueObjectPosition> position = ref.watch(catalogueObjectPositionStateProvider(objectKey));
  return CatalogueDetailSections(
    position: position,
    events: ref.watch(objectEventsStateProvider(ObjectEventsKey(object))),
    guidance: catalogueGuidanceFor(position, magnitude: object.magnitude),
  );
});


// ---------------------------------------------------------------------------
// A comet or asteroid found by search: no catalogue object, but JPL holds its orbit
// ---------------------------------------------------------------------------

/// A small body the person opened from an online search. It is an identity with a JPL designation and no
/// [CelestialObject], so the usual sections have nothing to read; this key lets the page ask JPL for the
/// orbit and compute from it instead.
@immutable
final class SmallBodyIdentityKey extends Equatable {
  const SmallBodyIdentityKey({required this.objectId, required this.designation, required this.name});

  /// The identity's canonical ID, which the observing service resolves from the saved identity note.
  final String objectId;

  /// JPL's designation, such as `C/2014 OG392`, the one thing the orbit is asked by.
  final String designation;

  final String name;

  @override
  List<Object?> get props => <Object?>[objectId, designation];
}

/// The designation JPL takes for a comet or asteroid, from what the saved identity holds, or null. The
/// identity's JPL alias is a normalised key (`2014OE4`: no `C/`, no space), which JPL does not accept, so the
/// name (`C/2014 OE4 (PANSTARRS)`, `433 Eros`, `73P-B/Schwassmann-Wachmann 3`) is read for it as well. Every
/// candidate passes the same check the sender applies.
String? smallBodyProviderDesignation({required String aliasText, required String name}) {
  final String head = name.split(' (').first.trim();
  final List<String?> candidates = <String?>[
    aliasText,
    head,
    RegExp(r'^[CPDXI]/[0-9]{4} [A-Z]{1,2}[0-9]{0,4}(-[A-Z]{1,2})?').firstMatch(head)?.group(0),
    RegExp(r'^[1-9][0-9]{0,3}[PDI](-[A-Z]{1,2})?').firstMatch(head)?.group(0),
    RegExp(r'^[0-9]{4} [A-Z]{2}[0-9]{0,4}').firstMatch(head)?.group(0),
    RegExp(r'^[1-9][0-9]{0,6}(?= |$)').firstMatch(head)?.group(0),
  ];
  for (final String? candidate in candidates) {
    if (candidate != null && SbdbTarget.designation(candidate) != null) return candidate;
  }
  return null;
}

/// The orbit solution of one designation, fetched once and kept for the life of the app, so a change of
/// place or date recomputes from it and asks JPL for nothing. Null when the designation cannot be sent.
final FutureProviderFamily<OrbitFetchResult?, String> smallBodyOrbitProvider =
    FutureProvider.family<OrbitFetchResult?, String>((Ref ref, String designation) async {
  final SbdbTarget? target = SbdbTarget.designation(designation);
  if (target == null) return null;
  final OrbitProviderClients clients = await ref.watch(orbitProviderClientsProvider.future);
  return clients.sbdb.fetch(target);
});

CataloguePositionLimit _limitOfCause(CatalogueUnsupportedCause cause) => switch (cause) {
      CatalogueUnsupportedCause.orbitOutsideValidity => CataloguePositionLimit.orbitOutsideDates,
      CatalogueUnsupportedCause.orbitQualityInsufficient => CataloguePositionLimit.orbitUncertain,
      CatalogueUnsupportedCause.orbitOutsideModel => CataloguePositionLimit.orbitOutsideModel,
      _ => CataloguePositionLimit.unavailable,
    };

CatalogueDetailSections _smallBodyLoading() => const CatalogueDetailSections(
      position: CurrentInput<CatalogueObjectPosition>.pending(null),
      events: CurrentInput<ObjectEvents>.pending(null),
      guidance: CatalogueGuidanceSection(CatalogueGuidanceState.loading),
    );

/// The JPL Horizons client, over the one registry every live request goes through.
final Provider<HorizonsEphemeris> horizonsEphemerisProvider =
    Provider<HorizonsEphemeris>((Ref ref) => HorizonsEphemeris(ref.watch(catalogueSearchProviderRegistryProvider)));

/// The position and the day's events from JPL Horizons, for a small body the device's own model cannot place
/// (an orbit too far from the date, or none held). Null when Horizons does not answer with a table, so the
/// caller keeps the model's own reason.
Future<CatalogueDetailSections?> _viaHorizons(
  Ref ref,
  SmallBodyIdentityKey identity, {
  required AstrContext observer,
  required AstronomyObserverSite site,
  required DateTime instant,
  required ObserverInputKey positionKey,
  required ObserverInputKey eventsKey,
}) async {
  final HorizonsEphemeris horizons = ref.read(horizonsEphemerisProvider);
  final double height = site.verifiedHeight?.metres ?? 0;
  Future<HorizonsAnswer> ask(DateTime start, DateTime stop, Duration step) => horizons.table(
      designation: identity.designation,
      latitudeDegrees: site.latitudeDegrees,
      longitudeDegrees: site.longitudeDegrees,
      heightMetres: height,
      startUtc: start,
      stopUtc: stop,
      step: step);

  final HorizonsAnswer now = await ask(instant, instant.add(const Duration(minutes: 1)), const Duration(minutes: 1));
  if (now.kind != HorizonsAnswerKind.table) return null;
  final HorizonsRow here = now.rows.first;
  final CurrentInput<CatalogueObjectPosition> position = CurrentInput<CatalogueObjectPosition>.ready(
      positionKey,
      CatalogueObjectPosition(instantUtc: here.utc, altitudeDegrees: here.elevationDegrees, azimuthDegrees: here.azimuthDegrees),
      availability: Availability.available);

  // The observer's civil day, as the rest of the page reads it.
  DateTime dayStart = instant.toUtc();
  DateTime dayEnd = dayStart.add(const Duration(days: 1));
  try {
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    final tz.TZDateTime local = tz.TZDateTime.from(observer.selectedDate, zone);
    dayStart = tz.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    dayEnd = tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc();
  } on tz.LocationNotFoundException {
    // Without the zone the day is the next 24 hours.
  }
  final HorizonsAnswer table = await ask(dayStart, dayEnd, const Duration(minutes: 10));
  CurrentInput<ObjectEvents> events;
  if (table.kind != HorizonsAnswerKind.table) {
    events = CurrentInput<ObjectEvents>.failed(eventsKey, ObjectInputUnsupported(CataloguePositionLimit.unavailable.pill),
        availability: Availability.unavailable);
  } else {
    final HorizonsDay day = deriveHorizonsDay(table.rows);
    final List<AstronomyCrossing> crossings = <AstronomyCrossing>[
      for (final DateTime t in day.rises) AstronomyCrossing(AstronomyCrossingKind.rise, t),
      for (final DateTime t in day.sets) AstronomyCrossing(AstronomyCrossingKind.set, t),
    ]..sort((AstronomyCrossing a, AstronomyCrossing b) => a.utc.compareTo(b.utc));
    AstronomyEventSlot slot(List<DateTime> times, AstronomyCrossingKind kind) => times.isEmpty
        ? const AstronomyEventAbsent()
        : AstronomyEventCrossings(<AstronomyCrossing>[for (final DateTime t in times) AstronomyCrossing(kind, t)]);
    final DailyAstronomyEvents value = DailyAstronomyEvents(
      startUtc: dayStart,
      endUtc: dayEnd,
      crossings: crossings,
      rise: slot(day.rises, AstronomyCrossingKind.rise),
      set: slot(day.sets, AstronomyCrossingKind.set),
      wholeDayState: switch (day.wholeDay) {
        'above' => AstronomyHorizonState.alwaysAbove,
        'below' => AstronomyHorizonState.alwaysBelow,
        _ => null,
      },
      peakAltitudeUtc: day.peakUtc,
    );
    events = CurrentInput<ObjectEvents>.ready(
        eventsKey,
        ObjectEvents(AstronomyComputed<DailyAstronomyEvents>(
            value,
            AstronomyProvenance(
                kernelSha256: 'jpl-horizons',
                timeSource: 'jpl-horizons',
                frame: 'apparent-azimuth-elevation',
                targetIdentity: AstronomyTargetIdentity.bodyCentre,
                site: site))),
        availability: Availability.available);
  }
  return CatalogueDetailSections(position: position, events: events, guidance: catalogueGuidanceFor(position, magnitude: null));
}

final FutureProviderFamily<CatalogueDetailSections, SmallBodyIdentityKey> _smallBodySectionsResultProvider =
    FutureProvider.family<CatalogueDetailSections, SmallBodyIdentityKey>((Ref ref, SmallBodyIdentityKey identity) async {
  final CatalogueDetailSections noOrbit = CatalogueDetailSections.identityOnly(CataloguePositionLimit.orbitNotLoaded);
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return _smallBodyLoading();
  final ObjectId? objectId = ObjectId.tryParse(identity.objectId);
  if (objectId == null) return noOrbit;
  final OrbitFetchResult? fetched = await ref.watch(smallBodyOrbitProvider(identity.designation).future);

  final DateTime now = ref.read(cataloguePositionClockProvider)();
  final DateTime instant = observer.isCurrentTime ? now : observer.selectedDate;
  final CatalogueDeviceObserving device = ref.read(catalogueObservingProvider);
  final AstronomyHeight? height = const JplOperationCoverage().effectiveHeight(site);
  final ObserverInputKey positionKey = ObserverInputKey.fromAstronomySite(site,
      model: 'object-position-smallbody-v1',
      effectiveHeight: height,
      instant: observer.isCurrentTime ? null : observer.selectedDate,
      identity: '${site.timeZoneId}|${identity.objectId}|${observer.isCurrentTime ? 'live' : 'selected'}');
  final ObserverInputKey eventsKey = ObserverInputKey.fromAstronomySite(site,
      model: 'object-events-smallbody-v1',
      effectiveHeight: height,
      instant: observerCivilDate(observer),
      identity: '${site.timeZoneId}|${identity.objectId}');

  Future<CatalogueDetailSections?> horizons() => _viaHorizons(ref, identity,
      observer: observer,
      site: site,
      instant: instant,
      positionKey: positionKey,
      eventsKey: eventsKey);

  // JPL did not give an orbit: Horizons can still place the object, so it is asked before giving up.
  if (fetched is! OrbitFetched) return await horizons() ?? noOrbit;
  final OrbitInput orbit = fetched.orbit.inputFor(objectId);

  CurrentInput<CatalogueObjectPosition> position;
  CurrentInput<ObjectEvents> events;
  try {
    final CatalogueObservation<CelestialPosition> seen =
        await device.position(CatalogueObservationRequest(objectId: objectId, site: site, instant: instant, orbit: orbit));
    position = switch (seen) {
      CatalogueObservationComputed<CelestialPosition>(:final CelestialPosition value) => CurrentInput<CatalogueObjectPosition>.ready(
          positionKey,
          CatalogueObjectPosition(instantUtc: value.time.toUtc(), altitudeDegrees: value.altitude, azimuthDegrees: value.azimuth),
          availability: Availability.available),
      CatalogueObservationNotComputed<CelestialPosition>(:final AstronomyOutcome<CelestialPosition> outcome) =>
        _failed(positionKey, outcome),
      CatalogueObservationUnsupported<CelestialPosition>(:final CatalogueUnsupportedCause cause) =>
        CurrentInput<CatalogueObjectPosition>.failed(
            positionKey, CataloguePositionRefused(_limitOfCause(cause)),
            availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]),
      _ => CurrentInput<CatalogueObjectPosition>.failed(
          positionKey, const CataloguePositionRefused(CataloguePositionLimit.unavailable),
          availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]),
    };
    final CatalogueObservation<DailyAstronomyEvents> day = await device
        .dailyEvents(CatalogueObservationRequest(objectId: objectId, site: site, instant: observer.selectedDate, orbit: orbit));
    events = switch (day) {
      CatalogueObservationComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value, :final AstronomyProvenance? astronomy)
          when astronomy != null =>
        CurrentInput<ObjectEvents>.ready(eventsKey, ObjectEvents(AstronomyComputed<DailyAstronomyEvents>(value, astronomy)),
            availability: value.isComplete ? Availability.available : Availability.partial),
      CatalogueObservationNotComputed<DailyAstronomyEvents>(:final AstronomyOutcome<DailyAstronomyEvents> outcome) =>
        CurrentInput<ObjectEvents>.ready(eventsKey, ObjectEvents(outcome), availability: availabilityOf(outcome)),
      CatalogueObservationUnsupported<DailyAstronomyEvents>(:final CatalogueUnsupportedCause cause) =>
        CurrentInput<ObjectEvents>.failed(eventsKey, ObjectInputUnsupported(_limitOfCause(cause).pill),
            availability: Availability.missingCoverage, limits: const <InputLimit>[_kNotRetryable]),
      _ => CurrentInput<ObjectEvents>.failed(eventsKey, ObjectInputUnsupported(identity.name), availability: Availability.missingCoverage),
    };
  } on Object catch (error) {
    position = _failed(positionKey, AstronomyFailure<CatalogueObjectPosition>(AstronomyFailureKind.calculation, recoverable: false, cause: error));
    events = CurrentInput<ObjectEvents>.failed(eventsKey, ObjectInputUnsupported(identity.name), availability: Availability.unavailable);
  }
  // The device's own model refused (an orbit too far from the date, say): Horizons places the object instead.
  if (position.value == null) {
    final CatalogueDetailSections? placed = await horizons();
    if (placed != null) return placed;
  }
  // A comet's total magnitude is no basis for a naked-eye verdict, so guidance stays at "brightness unknown".
  return CatalogueDetailSections(position: position, events: events, guidance: catalogueGuidanceFor(position, magnitude: null));
});

/// The sections of an opened comet or asteroid: loading while JPL is asked, then its position and events
/// from the orbit, or the one limit that says why not.
final ProviderFamily<CatalogueDetailSections, SmallBodyIdentityKey> catalogueSmallBodySectionsProvider =
    Provider.family<CatalogueDetailSections, SmallBodyIdentityKey>((Ref ref, SmallBodyIdentityKey identity) =>
        ref.watch(_smallBodySectionsResultProvider(identity)).when(
              data: (CatalogueDetailSections sections) => sections,
              loading: _smallBodyLoading,
              error: (Object _, StackTrace __) => CatalogueDetailSections.identityOnly(CataloguePositionLimit.orbitNotLoaded),
            ));
