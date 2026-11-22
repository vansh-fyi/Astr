import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../../../../features/context/presentation/providers/astr_context_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../data_layer/providers/cached_zone_repository_provider.dart';
import '../../../data_layer/repositories/cached_zone_repository.dart';
import '../../../data_layer/services/h3_service.dart';
import '../../data/repositories/light_pollution_repository.dart';
import '../../domain/entities/light_pollution.dart';
import '../../domain/repositories/i_light_pollution_service.dart';

// Repository - Uses CachedZoneRepository (remote API + Hive cache)
// An absent zone-table cell arrives as a Zone 1 measurement; request failure stays unavailable.
final Provider<ILightPollutionService> lightPollutionRepositoryProvider = Provider<ILightPollutionService>((Ref ref) {
  final CachedZoneRepository zoneRepository = ref.watch(cachedZoneRepositoryProvider);
  final H3Service h3Service = ref.watch(h3ServiceProvider);
  
  return LightPollutionRepository(
    zoneRepository: zoneRepository,
    h3Service: h3Service,
  );
});


/// How the zone input stands for dependent guidance at one place.
class ZoneGuidance {
  const ZoneGuidance.pending()
      : pending = true,
        limit = null;
  const ZoneGuidance.usable()
      : pending = false,
        limit = null;
  const ZoneGuidance.withheld(InputLimit this.limit) : pending = false;

  /// The zone for this place has not settled; guidance waits for it.
  final bool pending;

  /// Why the zone withholds guidance; null when it is usable.
  final InputLimit? limit;

  bool get usable => !pending && limit == null;
}

// State
class VisibilityState {

  const VisibilityState({
    required this.lightPollution,
    this.isLoading = false,
    this.error,
    this.availability,
    this.reason,
    this.location,
  });

  factory VisibilityState.initial() => VisibilityState(lightPollution: LightPollution.unknown());
  final LightPollution lightPollution;
  final bool isLoading;
  final String? error;

  /// Availability of the last result; null before any result.
  final Availability? availability;

  /// Why the last result failed or is stale, when known.
  final FailureReason? reason;

  /// The place this state describes; null before any request. A state for
  /// another place is never used for the current one.
  final GeoLocation? location;

  /// Zone eligibility for guidance at [place]. A measured value with
  /// available, partial or compatible stale availability is usable. A cell absent
  /// from the zone table arrives here as a Zone 1 payload (owner decision of
  /// 2026-11-07), so it is usable like any measurement. Only failures and
  /// unsupported requests withhold guidance: unsupported requests without Retry,
  /// corrupt and failed lookups with Retry. The generic missing-coverage and
  /// confirmed-absence availabilities are kept because weather and catalogue
  /// envelopes share the enum (docs/runtime-contracts.md, "Zone failure semantics").
  ZoneGuidance guidanceFor(GeoLocation place) {
    if (isLoading || availability == null || !samePlace(location, place)) return const ZoneGuidance.pending();
    final Availability a = availability!;
    if (lightPollution.isAvailable &&
        (a == Availability.available || a == Availability.partial || a == Availability.stale)) {
      return const ZoneGuidance.usable();
    }
    InputLimit limit(InputLimitation why, {required bool retryable}) =>
        InputLimit(GuidanceInput.lightPollution, why, retryable: retryable);
    if (a == Availability.missingCoverage || a == Availability.confirmedAbsence || reason == FailureReason.unsupportedRequest) {
      return ZoneGuidance.withheld(limit(InputLimitation.unsupported, retryable: false));
    }
    if (a == Availability.corrupt) return ZoneGuidance.withheld(limit(InputLimitation.corrupt, retryable: true));
    if (a == Availability.available || a == Availability.partial || a == Availability.stale) {
      // A payload that is not a valid measurement.
      return ZoneGuidance.withheld(limit(InputLimitation.invalidValues, retryable: true));
    }
    return ZoneGuidance.withheld(limit(InputLimitation.retrievalFailed, retryable: reason != FailureReason.denied));
  }

  /// Zones depend on coordinates only; a display name never changes them.
  static bool samePlace(GeoLocation? a, GeoLocation? b) =>
      a != null && b != null && a.latitude == b.latitude && a.longitude == b.longitude;

  VisibilityState copyWith({
    LightPollution? lightPollution,
    bool? isLoading,
    String? error,
    Availability? availability,
    FailureReason? reason,
  }) {
    return VisibilityState(
      lightPollution: lightPollution ?? this.lightPollution,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      availability: availability ?? this.availability,
      reason: reason,
      location: location,
    );
  }
}

// Notifier
class VisibilityNotifier extends StateNotifier<VisibilityState> {

  VisibilityNotifier(this._repository) : super(VisibilityState.initial());
  final ILightPollutionService _repository;

  int _generation = 0;

  void clear() {
    _generation++;
    if (mounted) state = VisibilityState.initial();
  }

  Future<void> fetchData(GeoLocation location) async {
    if (!mounted) return;
    final int generation = ++_generation;

    state = VisibilityState(lightPollution: LightPollution.unknown(), isLoading: true, location: location);

    final DataEnvelope<LightPollution> result = await _repository.getLightPollutionData(location);

    if (!mounted || generation != _generation) return;

    state = _settled(result, location);
  }

  /// Explicit Retry for the current place. The current limitation stays
  /// until the answer arrives, so Retry does not flash a loading state; the
  /// repository shares one request per zone, and a later place still wins.
  Future<void> retry() async {
    final GeoLocation? place = state.location;
    if (!mounted || place == null || state.isLoading) return;
    final int generation = ++_generation;
    final DataEnvelope<LightPollution> result = await _repository.getLightPollutionData(place);
    if (!mounted || generation != _generation) return;
    state = _settled(result, place);
  }

  /// A fresh state for every result, so a recovered lookup carries no old
  /// error or reason (copyWith cannot clear them).
  static VisibilityState _settled(DataEnvelope<LightPollution> result, GeoLocation location) {
    final LightPollution? data = result.payload;
    return VisibilityState(
      lightPollution: data ?? LightPollution.unknown(),
      error: data == null ? result.message ?? result.availability.name : null,
      availability: result.availability,
      reason: result.reason,
      location: location,
    );
  }
}

final StateNotifierProvider<VisibilityNotifier, VisibilityState> visibilityProvider = StateNotifierProvider<VisibilityNotifier, VisibilityState>((Ref ref) {
  final ILightPollutionService repository = ref.watch(lightPollutionRepositoryProvider);
  final VisibilityNotifier notifier = VisibilityNotifier(repository);

  // Listen (not watch) so the notifier isn't recreated on every context change.
  // ref.watch would dispose+recreate the notifier each time, causing the
  // "used after dispose" crash when async fetchData completes on a stale instance.
  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (AsyncValue<AstrContext>? previous, AsyncValue<AstrContext> next) {
    final GeoLocation? newLocation = next.valueOrNull?.location;
    final GeoLocation? oldLocation = previous?.valueOrNull?.location;
    if (newLocation == null) {
      notifier.clear();
    } else if (!VisibilityState.samePlace(newLocation, oldLocation)) {
      notifier.fetchData(newLocation);
    }
  });

  // Initial fetch if context is already available
  final AstrContext? currentContext = ref.read(astrContextProvider).valueOrNull;
  if (currentContext != null) {
    Future<void>.microtask(() => notifier.fetchData(currentContext.location));
  }

  return notifier;
});
