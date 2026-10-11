import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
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
// Missing coverage and request failure remain unavailable.
final Provider<ILightPollutionService> lightPollutionRepositoryProvider = Provider<ILightPollutionService>((Ref ref) {
  final CachedZoneRepository zoneRepository = ref.watch(cachedZoneRepositoryProvider);
  final H3Service h3Service = ref.watch(h3ServiceProvider);
  
  return LightPollutionRepository(
    zoneRepository: zoneRepository,
    h3Service: h3Service,
  );
});


// State
class VisibilityState {

  const VisibilityState({
    required this.lightPollution,
    this.isLoading = false,
    this.error,
    this.availability,
    this.reason,
  });

  factory VisibilityState.initial() => VisibilityState(lightPollution: LightPollution.unknown());
  final LightPollution lightPollution;
  final bool isLoading;
  final String? error;

  /// Availability of the last result; null before any result.
  final Availability? availability;

  /// Why the last result failed or is stale, when known.
  final FailureReason? reason;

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

    state = VisibilityState(lightPollution: LightPollution.unknown(), isLoading: true);

    final DataEnvelope<LightPollution> result = await _repository.getLightPollutionData(location);

    if (!mounted || generation != _generation) return;

    final LightPollution? data = result.payload;
    state = data == null
        ? state.copyWith(
            isLoading: false,
            error: result.message ?? result.availability.name,
            availability: result.availability,
            reason: result.reason,
          )
        : state.copyWith(isLoading: false, lightPollution: data, availability: result.availability, reason: result.reason);
  }
}

final StateNotifierProvider<VisibilityNotifier, VisibilityState> visibilityProvider = StateNotifierProvider<VisibilityNotifier, VisibilityState>((Ref ref) {
  final ILightPollutionService repository = ref.watch(lightPollutionRepositoryProvider);
  final VisibilityNotifier notifier = VisibilityNotifier(repository);

  // Listen (not watch) so the notifier isn't recreated on every context change.
  // ref.watch would dispose+recreate the notifier each time, causing the
  // "used after dispose" crash when async fetchData completes on a stale instance.
  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (AsyncValue<AstrContext>? previous, AsyncValue<AstrContext> next) {
    final GeoLocation? newLocation = next.value?.location;
    final GeoLocation? oldLocation = previous?.value?.location;
    if (newLocation == null) {
      notifier.clear();
    } else if (newLocation != oldLocation) {
      notifier.fetchData(newLocation);
    }
  });

  // Initial fetch if context is already available
  final AstrContext? currentContext = ref.read(astrContextProvider).value;
  if (currentContext != null) {
    Future<void>.microtask(() => notifier.fetchData(currentContext.location));
  }

  return notifier;
});
