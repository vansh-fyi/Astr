// The International Space Station at the shared observer and instant: one
// route-facing projection of position, passes, orbit freshness and cloud
// (Phase 17, ISS-02 to ISS-04; docs/runtime-contracts.md, "ISS tracking").
//
// Everything shown comes from one owned orbit solution, the verified ISS site
// and one input key. A change of place, instant or mode replaces the key at
// once; a new eligible orbit replaces position and passes together. Nothing
// here asks a provider for anything but the station's own element set, and no
// observer coordinate leaves the device except to the weather forecast the app
// already requests for that place.

import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/small_body_propagation.dart' show kilometresPerAu;
import '../../../../core/providers/iss_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/data/repositories/cached_weather_repository.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/domain/entities/weather_forecast.dart';
import '../../../dashboard/domain/repositories/i_weather_repository.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../data/artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion, normaliseAliasKey;
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../data/repositories/catalog_repository_impl.dart' show kIssNoradNumber;
import '../../data/repositories/celestrak_orbit_client.dart' show CelestrakDataset;
import '../../data/repositories/orbit_provider_transport.dart' show OrbitFetchFailure;
import '../../data/repositories/orbit_solution_repository.dart';
import '../../data/services/iss_pass_visibility.dart';
import '../../data/services/satellite_observing.dart' show SatelliteHorizon, SatelliteLook, SatelliteOrbitClass;
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import 'catalogue_observing_provider.dart';
import 'catalogue_recents_provider.dart';

/// Why a part of the ISS section shows `--:--`. Each value is one of the
/// pills of the UI contract; a cause shared by several parts is one value.
enum IssRefusal {
  /// The route's object is not the station. Nothing is asked or computed.
  notTheStation,

  /// No verified ground elevation for this place.
  elevationNeeded,

  /// The selected instant or date is outside what the calculation supports.
  dateUnsupported,

  /// No element set is held and none could be had, for a reason that is not
  /// the connection or the provider's pause.
  orbitUnavailable,

  /// The element set, or the provider's answer, cannot be used.
  orbitInvalid,

  /// No element-age limit applies to the station here, so nothing can be
  /// computed from any element set. The shipped station has a provisional one;
  /// this is the answer for a service with none.
  orbitUnqualified,

  /// The held element set is too old for the selected time.
  orbitTooOld,

  /// No connection and no saved element set.
  offlineNoOrbit,

  /// The provider's requests are stopped and no saved element set is usable.
  providerPaused,

  /// The calculation failed.
  calculationUnavailable,
}

/// What the provider said about the last attempt to refresh a usable element
/// set. The saved set keeps serving either way.
enum IssOrbitNotice {
  none,

  /// The last refresh could not reach the provider.
  offline,

  /// Requests to the provider are stopped or not allowed.
  paused,
}

/// The notice an element-set refresh failure gives beside saved data.
IssOrbitNotice issOrbitNoticeFor(OrbitFetchFailure? failure) => switch (failure) {
      null => IssOrbitNotice.none,
      OrbitFetchFailure.offline || OrbitFetchFailure.timeout => IssOrbitNotice.offline,
      OrbitFetchFailure.providerStopped ||
      OrbitFetchFailure.policyStateUnavailable ||
      OrbitFetchFailure.providerError ||
      OrbitFetchFailure.rejected ||
      OrbitFetchFailure.notApproved ||
      OrbitFetchFailure.unsupportedPlatform =>
        IssOrbitNotice.paused,
      _ => IssOrbitNotice.none,
    };

/// Why no element set is usable at all.
IssRefusal issRefusalForFetch(OrbitFetchFailure failure) => switch (failure) {
      OrbitFetchFailure.offline || OrbitFetchFailure.timeout => IssRefusal.offlineNoOrbit,
      OrbitFetchFailure.providerStopped ||
      OrbitFetchFailure.policyStateUnavailable ||
      OrbitFetchFailure.providerError ||
      OrbitFetchFailure.rejected ||
      OrbitFetchFailure.notApproved ||
      OrbitFetchFailure.unsupportedPlatform =>
        IssRefusal.providerPaused,
      OrbitFetchFailure.malformed ||
      OrbitFetchFailure.tooLarge ||
      OrbitFetchFailure.unsupportedVersion ||
      OrbitFetchFailure.unsupportedSolution ||
      OrbitFetchFailure.identityMismatch ||
      OrbitFetchFailure.ambiguous =>
        IssRefusal.orbitInvalid,
      OrbitFetchFailure.noRecord ||
      OrbitFetchFailure.noCurrentElements ||
      OrbitFetchFailure.decayed ||
      OrbitFetchFailure.backingOff ||
      OrbitFetchFailure.cadenceWait =>
        IssRefusal.orbitUnavailable,
    };

/// The provider's own statements that end the use of a held element set.
const Set<OrbitFetchFailure> _withdrawn = <OrbitFetchFailure>{
  OrbitFetchFailure.decayed,
  OrbitFetchFailure.noCurrentElements,
  OrbitFetchFailure.noRecord,
};

/// One section of the answer: a value, or why there is none.
sealed class IssResult<T> extends Equatable {
  const IssResult();
}

final class IssAvailable<T> extends IssResult<T> {
  const IssAvailable(this.value);

  final T value;

  @override
  List<Object?> get props => <Object?>[value];
}

final class IssUnavailable<T> extends IssResult<T> {
  const IssUnavailable(this.refusal, {this.limit});

  final IssRefusal refusal;

  /// The coverage limit behind [IssRefusal.dateUnsupported], when one is known.
  final AstronomyCoverageLimit? limit;

  @override
  List<Object?> get props => <Object?>[refusal, limit];
}

/// The station seen from the site at one instant.
final class IssPositionReading extends Equatable {
  const IssPositionReading({
    required this.instantUtc,
    required this.altitudeDegrees,
    required this.azimuthDegrees,
    required this.rangeKm,
    required this.solutionId,
  });

  final DateTime instantUtc;
  final double altitudeDegrees;
  final double azimuthDegrees;
  final double rangeKm;

  /// The element set it was computed from.
  final String solutionId;

  @override
  List<Object?> get props => <Object?>[instantUtc, altitudeDegrees, azimuthDegrees, rangeKm, solutionId];
}

/// What the forecast cloud cover of a pass describes.
enum IssCloudBasis {
  /// The time-weighted mean over the viewing intervals.
  viewingPeriod,

  /// The forecast hour that holds the geometric peak, for a pass with no
  /// viewing interval.
  peak,
}

sealed class IssCloudCover extends Equatable {
  const IssCloudCover();
}

final class IssCloudKnown extends IssCloudCover {
  const IssCloudKnown(this.percent, this.basis);

  final double percent;
  final IssCloudBasis basis;

  @override
  List<Object?> get props => <Object?>[percent, basis];
}

/// No eligible forecast for the period. The row stays: cloud never removes a
/// pass (D-13).
final class IssCloudUnknown extends IssCloudCover {
  const IssCloudUnknown();

  @override
  List<Object?> get props => const <Object?>[];
}

/// One pass of the window with its cloud. [id] is stable while the pass is.
final class IssTrackedPass extends Equatable {
  const IssTrackedPass({required this.id, required this.pass, required this.cloud});

  final int id;
  final IssPass pass;
  final IssCloudCover cloud;

  @override
  List<Object?> get props => <Object?>[id, pass, cloud];
}

/// The passes of one window and what ended it. An empty list is an answer.
final class IssPredictionWindow extends Equatable {
  const IssPredictionWindow({
    required this.fromUtc,
    required this.untilUtc,
    required this.horizon,
    required this.passes,
    required this.solutionId,
    this.sample,
  });

  final SatelliteLook? Function(DateTime)? sample;

  final DateTime fromUtc;
  final DateTime untilUtc;
  final SatelliteHorizon horizon;
  final List<IssTrackedPass> passes;
  final String solutionId;

  @override
  List<Object?> get props => <Object?>[fromUtc, untilUtc, horizon, passes, solutionId];
}

/// The element set, with its epoch and the time it was fetched kept apart. The
/// epoch decides what it may compute; the fetch time decides when to ask again.
final class IssOrbitDetails extends Equatable {
  const IssOrbitDetails({
    required this.solutionId,
    required this.epochUtc,
    required this.fetchedAt,
    required this.reopened,
    this.refreshFailure,
    this.retryAt,
    this.provisionalLimit = false,
    this.elements,
  });

  final String solutionId;

  /// When the elements are stated for, UTC.
  final DateTime epochUtc;

  /// When the provider gave them, UTC. A saved set keeps its own.
  final DateTime fetchedAt;

  /// Read from the saved copy, not from the provider.
  final bool reopened;

  /// Why the last refresh gave nothing newer, when it did not.
  final OrbitFetchFailure? refreshFailure;
  final DateTime? retryAt;

  /// The element-age limit behind what is computed is the provisional one (the
  /// owner's decision of 2026-12-25), not a qualified one. The route says so.
  final bool provisionalLimit;
  final SatelliteMeanElements? elements;

  IssOrbitNotice get notice => issOrbitNoticeFor(refreshFailure);

  IssOrbitDetails withRefresh(OrbitFetchFailure? failure, DateTime? retryAt) => IssOrbitDetails(
        solutionId: solutionId,
        epochUtc: epochUtc,
        fetchedAt: fetchedAt,
        reopened: reopened,
        refreshFailure: failure,
        retryAt: retryAt,
        provisionalLimit: provisionalLimit,
        elements: elements,
      );

  @override
  List<Object?> get props =>
      <Object?>[solutionId, epochUtc, fetchedAt, reopened, refreshFailure, retryAt, provisionalLimit, elements];
}

/// The projection a screen reads. While [isLoading] nothing depends on the
/// place or instant of [key]: position and passes are null.
final class IssTracking extends Equatable {
  const IssTracking({
    required this.key,
    required this.isLoading,
    required this.isLive,
    this.instantUtc,
    this.orbit,
    this.position,
    this.predictions,
  });

  const IssTracking.pending({this.key, this.orbit, this.isLive = true})
      : isLoading = true,
        instantUtc = null,
        position = null,
        predictions = null;

  /// Everything refused for one cause.
  IssTracking.refused(IssRefusal refusal, {this.key, this.orbit, this.isLive = true, this.instantUtc})
      : isLoading = false,
        position = IssUnavailable<IssPositionReading>(refusal),
        predictions = IssUnavailable<IssPredictionWindow>(refusal);

  /// The one text of the manoeuvre note (D-03).
  static const String manoeuvreNote = 'Station manoeuvres can shift pass times.';

  /// The inputs this belongs to; null before a place is selected.
  final ObserverInputKey? key;
  final bool isLoading;

  /// Whether the instant follows the clock. In manual mode it is pinned.
  final bool isLive;

  /// The instant of [position].
  final DateTime? instantUtc;

  /// Null until an element set is known, and when none is held.
  final IssOrbitDetails? orbit;
  final IssResult<IssPositionReading>? position;
  final IssResult<IssPredictionWindow>? predictions;

  @override
  List<Object?> get props => <Object?>[key, isLoading, isLive, instantUtc, orbit, position, predictions];
}

/// Local timing. [tick] only moves the station along its own orbit; it never
/// asks a provider and never searches for passes. A live window older than
/// [windowRoll] is searched again from the clock.
final class IssTrackingCadence extends Equatable {
  const IssTrackingCadence({this.tick = const Duration(seconds: 1), this.windowRoll = const Duration(hours: 6)});

  final Duration tick;
  final Duration windowRoll;

  @override
  List<Object?> get props => <Object?>[tick, windowRoll];
}

final Provider<IssTrackingCadence> issTrackingCadenceProvider =
    Provider<IssTrackingCadence>((Ref ref) => const IssTrackingCadence());

/// The source of local ticks. It is listened to only while a detail watches
/// the projection.
final Provider<Stream<void> Function()> issTickerProvider = Provider<Stream<void> Function()>((Ref ref) {
  final Duration tick = ref.watch(issTrackingCadenceProvider).tick;
  return () => Stream<void>.periodic(tick);
});

/// The forecast for exactly these coordinates, asked for by place so that a
/// late answer cannot belong to another selection. Only a cached repository
/// can answer.
final Provider<Future<DataEnvelope<WeatherForecast>> Function(GeoLocation)> issCloudForecastProvider =
    Provider<Future<DataEnvelope<WeatherForecast>> Function(GeoLocation)>((Ref ref) {
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  return (GeoLocation location) async {
    if (repository is! CachedWeatherRepository) {
      return const DataEnvelope<WeatherForecast>.failed(FailureReason.unsupportedRequest);
    }
    return repository.getForecast(location);
  };
});

/// Cloud cover for one pass from [forecast], which must be for the same site.
///
/// A pass with viewing intervals reads the time-weighted mean over them; any
/// other pass reads the forecast hour holding its geometric peak. An interval
/// whose start or end is clipped reaches to the pass's own end, or to the
/// window's. Any hour that is missing or invalid makes the whole value unknown:
/// no partial mean is offered. The classification is never read from weather.
IssCloudCover issCloudCover(
  IssPass pass, {
  required DateTime fromUtc,
  required DateTime untilUtc,
  required DataEnvelope<WeatherForecast>? forecast,
  required DateTime now,
}) {
  final WeatherForecast? payload = forecast?.payload;
  if (forecast == null || payload == null) return const IssCloudUnknown();
  final IssVisibility visibility = pass.visibility;
  final List<(DateTime, DateTime)> spans = visibility is IssLikelyVisible
      ? <(DateTime, DateTime)>[
          for (final IssViewingInterval interval in visibility.intervals)
            (
              interval.startUtc ?? pass.geometric.riseUtc ?? fromUtc,
              interval.endUtc ?? pass.geometric.setUtc ?? untilUtc,
            ),
        ]
      : <(DateTime, DateTime)>[(pass.geometric.peakUtc, pass.geometric.peakUtc)];
  final IssCloudBasis basis = visibility is IssLikelyVisible ? IssCloudBasis.viewingPeriod : IssCloudBasis.peak;

  final List<DateTime> instants = <DateTime>[];
  double weighted = 0;
  int covered = 0;
  int total = 0;
  for (final (DateTime a, DateTime b) in spans) {
    final int length = b.difference(a).inMicroseconds;
    if (length <= 0) {
      final HourlyForecast? hour = WeatherGuidanceEligibility.hourAt(payload, a);
      if (hour == null) return const IssCloudUnknown();
      instants.add(a);
      weighted += hour.cloudCover;
      covered += 1;
      total += 1;
      continue;
    }
    total += length;
    for (final HourlyForecast hour in payload.hours) {
      final DateTime from = hour.time.isAfter(a) ? hour.time : a;
      final DateTime hourEnd = hour.time.add(const Duration(hours: 1));
      final DateTime to = hourEnd.isBefore(b) ? hourEnd : b;
      final int overlap = to.difference(from).inMicroseconds;
      if (overlap <= 0) continue;
      instants.add(from);
      weighted += overlap * hour.cloudCover;
      covered += overlap;
    }
  }
  if (total == 0 || covered != total || instants.isEmpty) return const IssCloudUnknown();
  final WeatherGuidanceEligibility eligibility =
      WeatherGuidanceEligibility.evaluate(envelope: forecast, instants: instants, now: now);
  if (!eligibility.usable) return const IssCloudUnknown();
  return IssCloudKnown(weighted / total, basis);
}

const String _model = 'iss-tracking-v1';

/// The projection of the station for the canonical visit `objectId`: the
/// object the route opened, already followed to its canonical identity.
///
/// For any other object it answers [IssRefusal.notTheStation] and asks nothing.
/// The visit's ownership is captured before the provider is asked for anything,
/// so a result for an object evicted or reopened since is dropped, and an
/// object that is not a recent is computed for this screen only and kept
/// nowhere.
final AutoDisposeStateNotifierProviderFamily<IssTrackingController, IssTracking, ObjectId> issTrackingProvider =
    StateNotifierProvider.autoDispose.family<IssTrackingController, IssTracking, ObjectId>(
        (Ref ref, ObjectId objectId) {
  final IssTrackingController controller = IssTrackingController(ref, objectId);
  if (objectId != IssObserving.objectId) return controller;
  // The retained copy belongs to the object's Recents slot.
  invalidateWhenEvicted(ref, objectId.value);
  ref
    ..listen<AsyncValue<AstrContext>>(astrContextProvider, (_, __) => controller.inputsChanged())
    ..listen<CurrentInput<IssObserverSite>>(issObserverSiteProvider, (_, __) => controller.inputsChanged())
    ..listen<AsyncValue<void>>(weatherRevisionProvider, (_, __) => controller.weatherChanged());
  // While no age limit applies to the station nothing is computed, so nothing
  // moves and no clock needs to wake the app every second.
  final bool computes = ref.read(satelliteObservingProvider).hasElementAgeFor(objectId, SatelliteOrbitClass.nearEarth);
  controller.start(computes ? ref.read(issTickerProvider)() : const Stream<void>.empty());
  return controller;
});

/// What one projection was computed for.
final class _Inputs extends Equatable {
  const _Inputs({required this.site, required this.live, required this.anchorUtc, required this.solutionId});

  final AstronomyObserverSite site;
  final bool live;
  final DateTime anchorUtc;
  final String solutionId;

  @override
  List<Object?> get props => <Object?>[site, live, anchorUtc, solutionId];
}

final class _Projection {
  _Projection({
    required this.inputs,
    required this.key,
    required this.orbit,
    required this.details,
    required this.predictions,
    required this.position,
  });

  final _Inputs inputs;
  final ObserverInputKey key;
  final SatelliteOrbitInput orbit;

  /// The element set's details as they were when this was computed, so the
  /// freshness shown always belongs to the solution behind the numbers.
  final IssOrbitDetails? details;
  final IssResult<IssPredictions> predictions;
  final IssResult<IssPositionReading> position;
}

class IssTrackingController extends StateNotifier<IssTracking> {
  IssTrackingController(this._ref, this._id)
      : super(_id == IssObserving.objectId
            ? const IssTracking.pending()
            : IssTracking.refused(IssRefusal.notTheStation));

  final Ref _ref;
  final ObjectId _id;

  StreamSubscription<void>? _ticks;

  /// Each newer projection owns the state; an earlier answer is dropped.
  int _generation = 0;
  int _orbitGeneration = 0;
  int _positionGeneration = 0;
  int _cloudGeneration = 0;

  _Inputs? _inFlight;
  _Projection? _projection;
  IssResult<IssPositionReading>? _position;

  SatelliteOrbitInput? _orbitInput;
  IssOrbitDetails? _orbitDetails;
  IssRefusal? _orbitRefusal;
  bool _orbitAsked = false;
  bool _orbitBusy = false;
  DateTime? _orbitCheckAt;

  DateTime? _liveAnchor;

  ({GeoLocation place, DataEnvelope<WeatherForecast> envelope})? _forecast;
  IssResult<IssPredictionWindow>? _window;

  static final NamespacedAlias stationAlias = NamespacedAlias.tryCreate(
    namespaceWire: 'norad',
    text: kIssNoradNumber,
    key: normaliseAliasKey('norad', kIssNoradNumber),
    normaliserVersion: kCatalogueNormaliserVersion,
  )!;

  IssTrackingCadence get _cadence => _ref.read(issTrackingCadenceProvider);

  void start(Stream<void> ticks) {
    _ticks = ticks.listen((_) => _onTick());
    unawaited(_resolveOrbit());
    _reconcile();
  }

  @override
  void dispose() {
    unawaited(_ticks?.cancel());
    super.dispose();
  }

  /// The place, the selected instant or mode, or the site's height changed.
  void inputsChanged() => _reconcile();

  /// The weather cache changed. Passes are not searched again.
  void weatherChanged() => unawaited(_loadCloud());

  void _emit(IssTracking next) {
    if (mounted && state != next) state = next;
  }

  /// Drops any projection still being computed.
  void _supersede() {
    _generation++;
    _inFlight = null;
  }

  // --- Orbit ---------------------------------------------------------------

  /// Asks the repository for the station's element set. The owning ticket and
  /// the currency check are captured before it is asked, so nothing is kept
  /// for an object that is no longer the one that asked.
  Future<void> _resolveOrbit() async {
    if (!mounted || _orbitBusy) return;
    // The station is a near-Earth orbit. While no age limit applies to it
    // nothing can be computed from any element set, so none is asked for:
    // opening the route sends no request to the element provider. The shipped
    // station has the provisional limit, so it asks.
    if (!_ref.read(satelliteObservingProvider).hasElementAgeFor(_id, SatelliteOrbitClass.nearEarth)) {
      _orbitAsked = true;
      _orbitRefusal = IssRefusal.orbitUnqualified;
      _reconcile();
      return;
    }
    final int generation = ++_orbitGeneration;
    _orbitBusy = true;
    final OwnershipGuard guard = captureOwnership(_ref, _id.value);
    bool current() => mounted && generation == _orbitGeneration && guard.stillCurrent;
    final IssObserving iss = _ref.read(issObservingProvider);
    final DateTime Function() clock = _ref.read(orbitClockProvider);

    OrbitLookup? answer;
    try {
      answer = await iss.resolveOrbit(stationAlias, inputsCurrent: current);
    } on Object {
      answer = null;
    }
    if (generation == _orbitGeneration) _orbitBusy = false;
    if (!current()) return;
    _orbitAsked = true;
    DateTime? retryAt;
    switch (answer) {
      case final OrbitSolutionFound found:
        retryAt = found.retryAt;
        await _adopt(found, iss, current);
      case OrbitSolutionUnavailable(:final OrbitFetchFailure failure, retryAt: final DateTime? at):
        retryAt = at;
        _orbitFailed(failure, at);
      case OrbitIdentityUnresolved():
        _orbitFailed(null, null);
      case OrbitLookupSuperseded():
        return;
      case null:
        _orbitFailed(null, null);
    }
    if (!current()) return;
    final DateTime next = clock().toUtc().add(CelestrakDataset.gp.cadence);
    _orbitCheckAt = retryAt != null && retryAt.isAfter(next) ? retryAt : next;
    _reconcile();
  }

  Future<void> _adopt(OrbitSolutionFound found, IssObserving iss, bool Function() current) async {
    final OrbitInput input = found.input;
    if (found.objectId != _id || input is! SatelliteOrbitInput || input.objectId != _id) {
      _orbitFailed(OrbitFetchFailure.identityMismatch, null);
      return;
    }
    // A recent whose ownership this work held when it asked is retained by the
    // repository itself. A visit that settled while the provider answered is
    // retained here, under the token it holds now, taken before anything is
    // written; an object that is not a recent is retained nowhere.
    if (found.retention == null && !found.reopened) {
      final OwnershipToken? token = _ref.read(catalogueRecentsStoreProvider)?.tokenFor(_id);
      if (token != null) {
        await iss.retainOrbit(token, found, inputsCurrent: current);
        if (!current()) return;
      }
    }
    _orbitInput = input;
    _orbitRefusal = null;
    _orbitDetails = IssOrbitDetails(
      solutionId: input.solutionId,
      epochUtc: input.epoch.toUtc(),
      fetchedAt: found.fetchedAt.toUtc(),
      reopened: found.reopened,
      refreshFailure: found.refreshFailure,
      retryAt: found.retryAt,
      provisionalLimit: _ref.read(satelliteObservingProvider).isProvisionalFor(_id, SatelliteOrbitClass.nearEarth),
      elements: input.elements,
    );
  }

  /// A refresh that gave nothing. A held set keeps serving unless the provider
  /// itself withdrew it; a failure with no set held is the section's cause.
  void _orbitFailed(OrbitFetchFailure? failure, DateTime? retryAt) {
    final IssOrbitDetails? held = _orbitDetails;
    if (held != null && failure != null && !_withdrawn.contains(failure)) {
      _orbitDetails = held.withRefresh(failure, retryAt);
      return;
    }
    _orbitInput = null;
    _orbitDetails = null;
    _orbitRefusal = failure == null ? IssRefusal.orbitInvalid : issRefusalForFetch(failure);
    _projection = null;
    _position = null;
    _window = null;
    _supersede();
  }

  // --- Reconciling the inputs ----------------------------------------------

  DateTime _anchorFor(AstrContext context, bool live) {
    if (!live) return context.selectedDate.toUtc();
    final DateTime now = _ref.read(observerClockProvider)().toUtc();
    final DateTime? held = _liveAnchor;
    if (held != null && !now.isBefore(held) && now.difference(held) < _cadence.windowRoll) return held;
    return _liveAnchor = now;
  }

  void _reconcile() {
    if (!mounted || _id != IssObserving.objectId) return;
    final AstrContext? context = _ref.read(astrContextProvider).asData?.value;
    final CurrentInput<IssObserverSite> siteInput = _ref.read(issObserverSiteProvider);
    if (context == null) {
      _supersede();
      _emit(IssTracking.pending(orbit: _orbitDetails));
      return;
    }
    final bool live = context.isCurrentTime;
    final DateTime anchor = _anchorFor(context, live);
    final IssObserverSite? site = siteInput.value;
    final String mode = live ? 'live' : 'manual';
    ObserverInputKey keyFor(String? solutionId) {
      final String identity = '$mode|${solutionId ?? 'none'}';
      return site is IssSiteQualified
          ? ObserverInputKey.fromAstronomySite(site.site,
              model: _model, effectiveHeight: site.site.verifiedHeight, instant: anchor, identity: identity)
          : ObserverInputKey.fromContext(context, model: _model, instant: anchor, identity: identity);
    }

    if (site == null) {
      _supersede();
      if (siteInput.hasError) {
        _emit(IssTracking.refused(IssRefusal.calculationUnavailable,
            key: keyFor(null), orbit: _orbitDetails, isLive: live, instantUtc: anchor));
      } else {
        _emit(IssTracking.pending(key: keyFor(null), orbit: _orbitDetails, isLive: live));
      }
      return;
    }
    if (site is IssSiteUnavailable) {
      _supersede();
      _emit(IssTracking.refused(
          site.refusal == IssSiteRefusal.conversionUnavailable
              ? IssRefusal.calculationUnavailable
              : IssRefusal.elevationNeeded,
          key: keyFor(_orbitDetails?.solutionId),
          orbit: _orbitDetails,
          isLive: live,
          instantUtc: anchor));
      return;
    }
    final AstronomyObserverSite qualified = (site as IssSiteQualified).site;
    final SatelliteOrbitInput? orbit = _orbitInput;
    if (orbit == null) {
      _supersede();
      final IssRefusal? refusal = _orbitRefusal;
      _emit(!_orbitAsked || refusal == null
          ? IssTracking.pending(key: keyFor(null), isLive: live)
          : IssTracking.refused(refusal, key: keyFor(null), isLive: live, instantUtc: anchor));
      return;
    }

    final _Inputs inputs = _Inputs(site: qualified, live: live, anchorUtc: anchor, solutionId: orbit.solutionId);
    final ObserverInputKey key = keyFor(orbit.solutionId);
    final _Projection? held = _projection;
    if (held != null && held.inputs == inputs) {
      if (_inFlight != null) _supersede();
      _publish();
      return;
    }
    if (_inFlight == inputs) return;
    // Only the element set changed: the old projection stays until the new
    // one is whole, so position and passes are replaced together.
    final bool orbitOnly = held != null &&
        held.inputs.site == inputs.site &&
        held.inputs.live == inputs.live &&
        held.inputs.anchorUtc == inputs.anchorUtc;
    _supersede();
    _inFlight = inputs;
    if (!orbitOnly) _emit(IssTracking.pending(key: key, orbit: _orbitDetails, isLive: live));
    unawaited(_compute(inputs, key, orbit));
  }

  // --- One projection ------------------------------------------------------

  Future<void> _compute(_Inputs inputs, ObserverInputKey key, SatelliteOrbitInput orbit) async {
    final int generation = _generation;
    final OwnershipGuard guard = captureOwnership(_ref, _id.value);
    bool current() => mounted && generation == _generation && guard.stillCurrent;
    final IssObserving iss = _ref.read(issObservingProvider);
    final CatalogueObservationRequest request = CatalogueObservationRequest(
        objectId: _id, site: inputs.site, instant: inputs.anchorUtc, orbit: orbit);

    IssResult<IssPredictions> predictions;
    IssResult<IssPositionReading> position;
    try {
      final CatalogueObservation<IssPredictions> passes = await iss.predictions(request);
      if (!current()) return;
      predictions = _result<IssPredictions, IssPredictions>(passes, (IssPredictions v) => v);
      final CatalogueObservation<CelestialPosition> look = await iss.position(request);
      if (!current()) return;
      position = _reading(look, inputs.anchorUtc, orbit.solutionId);
    } on Object {
      if (!current()) return;
      predictions = const IssUnavailable<IssPredictions>(IssRefusal.calculationUnavailable);
      position = const IssUnavailable<IssPositionReading>(IssRefusal.calculationUnavailable);
    }
    _inFlight = null;
    _projection = _Projection(
        inputs: inputs,
        key: key,
        orbit: orbit,
        details: _orbitDetails,
        predictions: predictions,
        position: position);
    _position = position;
    _rebuildWindow();
    _publish();
    unawaited(_loadCloud());
  }

  IssResult<IssPositionReading> _reading(CatalogueObservation<CelestialPosition> look, DateTime at, String solutionId) =>
      _result<CelestialPosition, IssPositionReading>(
          look,
          (CelestialPosition p) => IssPositionReading(
                instantUtc: at,
                altitudeDegrees: p.altitude,
                azimuthDegrees: p.azimuth,
                rangeKm: p.distance * kilometresPerAu,
                solutionId: solutionId,
              ));

  static IssResult<R> _result<T, R>(CatalogueObservation<T> answer, R Function(T) read) => switch (answer) {
        CatalogueObservationComputed<T>(:final T value) => IssAvailable<R>(read(value)),
        CatalogueObservationUnsupported<T>(:final CatalogueUnsupportedCause cause) =>
          IssUnavailable<R>(_refusalFor(cause)),
        CatalogueObservationNotComputed<T>(:final AstronomyOutcome<T> outcome) => switch (outcome) {
            AstronomyDateUnsupported<T>(:final AstronomyCoverageLimit limit) =>
              IssUnavailable<R>(IssRefusal.dateUnsupported, limit: limit),
            AstronomyVerifiedHeightRequired<T>() => IssUnavailable<R>(IssRefusal.elevationNeeded),
            _ => IssUnavailable<R>(IssRefusal.calculationUnavailable),
          },
        CatalogueObservationUnidentified<T>() => IssUnavailable<R>(IssRefusal.calculationUnavailable),
      };

  static IssRefusal _refusalFor(CatalogueUnsupportedCause cause) => switch (cause) {
        CatalogueUnsupportedCause.orbitAgeUnqualified => IssRefusal.orbitUnqualified,
        CatalogueUnsupportedCause.orbitOutsideValidity => IssRefusal.orbitTooOld,
        CatalogueUnsupportedCause.orbitSolutionMissing => IssRefusal.orbitUnavailable,
        CatalogueUnsupportedCause.orbitSolutionRejected ||
        CatalogueUnsupportedCause.orbitDecayed ||
        CatalogueUnsupportedCause.orbitModelUnavailable ||
        CatalogueUnsupportedCause.orbitQualityInsufficient ||
        CatalogueUnsupportedCause.orbitOutsideModel =>
          IssRefusal.orbitInvalid,
        _ => IssRefusal.calculationUnavailable,
      };

  /// The passes with the cloud forecast for this site, when there is one.
  void _rebuildWindow() {
    final _Projection? projection = _projection;
    if (projection == null) {
      _window = null;
      return;
    }
    final IssResult<IssPredictions> result = projection.predictions;
    switch (result) {
      case IssUnavailable<IssPredictions>(:final IssRefusal refusal, :final AstronomyCoverageLimit? limit):
        _window = IssUnavailable<IssPredictionWindow>(refusal, limit: limit);
      case IssAvailable<IssPredictions>(:final IssPredictions value):
        final ({GeoLocation place, DataEnvelope<WeatherForecast> envelope})? forecast = _forecast;
        final AstronomyObserverSite site = projection.inputs.site;
        final DataEnvelope<WeatherForecast>? weather = forecast != null &&
                forecast.place.latitude == site.latitudeDegrees &&
                forecast.place.longitude == site.longitudeDegrees
            ? forecast.envelope
            : null;
        final DateTime now = _ref.read(observerClockProvider)();
        _window = IssAvailable<IssPredictionWindow>(IssPredictionWindow(
          fromUtc: value.fromUtc,
          untilUtc: value.untilUtc,
          horizon: value.horizon,
          sample: value.sample,
          solutionId: projection.inputs.solutionId,
          passes: List<IssTrackedPass>.unmodifiable(<IssTrackedPass>[
            for (final IssPass pass in value.passes)
              IssTrackedPass(
                id: pass.geometric.peakUtc.microsecondsSinceEpoch,
                pass: pass,
                cloud: issCloudCover(pass,
                    fromUtc: value.fromUtc, untilUtc: value.untilUtc, forecast: weather, now: now),
              ),
          ]),
        ));
    }
  }

  void _publish() {
    final _Projection? projection = _projection;
    final IssResult<IssPositionReading>? position = _position;
    final IssResult<IssPredictionWindow>? window = _window;
    if (projection == null || position == null || window == null) return;
    _emit(IssTracking(
      key: projection.key,
      isLoading: false,
      isLive: projection.inputs.live,
      instantUtc: position is IssAvailable<IssPositionReading> ? position.value.instantUtc : projection.inputs.anchorUtc,
      orbit: _orbitDetails?.solutionId == projection.inputs.solutionId ? _orbitDetails : projection.details,
      position: position,
      predictions: window,
    ));
  }

  // --- Weather -------------------------------------------------------------

  /// The forecast for the projection's own site. It annotates rows after they
  /// are classified and never adds, removes or reorders one.
  Future<void> _loadCloud() async {
    final _Projection? projection = _projection;
    if (!mounted || projection == null || projection.predictions is! IssAvailable<IssPredictions>) return;
    final AstronomyObserverSite site = projection.inputs.site;
    final GeoLocation place = GeoLocation(latitude: site.latitudeDegrees, longitude: site.longitudeDegrees);
    final int generation = ++_cloudGeneration;
    DataEnvelope<WeatherForecast> envelope;
    try {
      envelope = await _ref.read(issCloudForecastProvider)(place);
    } on Object {
      envelope = const DataEnvelope<WeatherForecast>.failed(FailureReason.providerUnavailable);
    }
    final _Projection? now = _projection;
    if (!mounted || generation != _cloudGeneration || now == null || now.inputs.site != site) return;
    _forecast = (place: place, envelope: envelope);
    _rebuildWindow();
    _publish();
  }

  // --- Local ticks ---------------------------------------------------------

  void _onTick() {
    if (!mounted) return;
    final AstrContext? context = _ref.read(astrContextProvider).asData?.value;
    if (context == null || !context.isCurrentTime) return;
    final DateTime? due = _orbitCheckAt;
    if (due != null && !_orbitBusy && !_ref.read(orbitClockProvider)().toUtc().isBefore(due)) {
      unawaited(_resolveOrbit());
    }
    final DateTime now = _ref.read(observerClockProvider)().toUtc();
    final _Projection? projection = _projection;
    if (projection == null || _inFlight != null || !projection.inputs.live) return;
    if (now.difference(projection.inputs.anchorUtc) >= _cadence.windowRoll) {
      _reconcile();
      return;
    }
    unawaited(_moveStation(projection, now));
  }

  /// The station at [at] from the projection's own element set: no provider is
  /// asked and no pass is searched.
  Future<void> _moveStation(_Projection projection, DateTime at) async {
    if (projection.predictions is IssUnavailable<IssPredictions> && projection.position is IssUnavailable) return;
    final int token = ++_positionGeneration;
    final OwnershipGuard guard = captureOwnership(_ref, _id.value);
    IssResult<IssPositionReading> result;
    try {
      result = _reading(
          await _ref.read(issObservingProvider).position(CatalogueObservationRequest(
              objectId: _id, site: projection.inputs.site, instant: at, orbit: projection.orbit)),
          at,
          projection.inputs.solutionId);
    } on Object {
      result = const IssUnavailable<IssPositionReading>(IssRefusal.calculationUnavailable);
    }
    if (!mounted ||
        token != _positionGeneration ||
        !guard.stillCurrent ||
        !identical(projection, _projection) ||
        _inFlight != null) {
      return;
    }
    _position = result;
    _publish();
  }
}
