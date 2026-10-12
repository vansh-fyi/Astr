import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';

/// The observing night for the shared observer selection. Waits for a resolved
/// selection rather than inventing a window around the device clock.
final FutureProvider<ObservingNight> nightWindowProvider = FutureProvider<ObservingNight>((FutureProviderRef<ObservingNight> ref) async {
  final IObservingEphemeris astronomyService = ref.watch(observingEphemerisProvider);
  final AstrContext astrContext = await ref.watch(astrContextProvider.future);
  return astronomyService.getObservingNight(
    instant: astrContext.selectedDate,
    lat: astrContext.location.latitude,
    long: astrContext.location.longitude,
  );
});
