import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/astronomy/domain/entities/observing_night.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../../features/context/domain/entities/observer_elevation.dart';
import '../../features/context/domain/entities/observer_selection.dart';
import '../../features/context/presentation/providers/astr_context_provider.dart';
import '../../features/dashboard/presentation/providers/night_window_provider.dart';
import '../../features/dashboard/presentation/providers/weather_provider.dart';
import '../data/data_envelope.dart';

/// The shared observer with its observing night and elevation. Elevation is
/// left pending while it reloads, so a previous place's value is never shown
/// for the current one.
final FutureProvider<ObserverSelection> observerSelectionProvider =
    FutureProvider<ObserverSelection>((Ref ref) async {
  final AstrContext context = await ref.watch(astrContextProvider.future);
  final ObservingNight night = await ref.watch(nightWindowProvider.future);
  final AsyncValue<DataEnvelope<ObserverElevation>> elevation = ref.watch(observerElevationProvider);
  return ObserverSelection(
    context: context,
    night: night,
    elevation: elevation.isLoading
        ? null
        : elevation.hasError
            ? const DataEnvelope<ObserverElevation>.failed(FailureReason.providerUnavailable)
            : elevation.valueOrNull,
  );
});
