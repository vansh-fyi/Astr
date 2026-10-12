import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';

final FutureProviderFamily<DateTime?, CelestialBody> highlightTimeProvider = FutureProvider.family<DateTime?, CelestialBody>((FutureProviderRef<DateTime?> ref, CelestialBody body) async {
  final IObservingEphemeris astronomyService = ref.watch(observingEphemerisProvider);
  final AsyncValue<AstrContext> contextState = ref.watch(astrContextProvider);
  
  if (!contextState.hasValue) {
    return null;
  }
  
  final AstrContext astrContext = contextState.value!;
  
  try {
    final Map<String, DateTime?> times = await astronomyService.calculateRiseSetTransit(
      body: body,
      date: astrContext.selectedDate,
      lat: astrContext.location.latitude,
      long: astrContext.location.longitude,
    );
    return times['transit'];
  } catch (e) {
    return null;
  }
});
