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
import '../../domain/identity/catalog_object.dart';
import 'catalogue_recents_provider.dart';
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
    return CurrentInput<CatalogueObjectPosition>.failed(
        key, const CataloguePositionRefused(CataloguePositionLimit.noDirection),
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
/// Keyed on [CatalogueObjectKey], never on the object: see the key's note. The
/// rise, set and transit families it reads for the events are still keyed on
/// the object and so on its id alone (a named residual of plan 18-21).
final ProviderFamily<CatalogueDetailSections, CatalogueObjectKey> catalogueDetailSectionsProvider =
    Provider.family<CatalogueDetailSections, CatalogueObjectKey>((Ref ref, CatalogueObjectKey objectKey) {
  final CelestialObject object = objectKey.object;
  final CurrentInput<CatalogueObjectPosition> position = ref.watch(catalogueObjectPositionStateProvider(objectKey));
  return CatalogueDetailSections(
    position: position,
    events: ref.watch(objectEventsStateProvider(object)),
    guidance: catalogueGuidanceFor(position, magnitude: object.magnitude),
  );
});
