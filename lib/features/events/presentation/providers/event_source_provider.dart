// The one source of celestial events (Phase 19 plan 15; D-01, D-02).
//
// Every screen obtains events through [celestialEventSourceProvider]; nothing else constructs a source. The
// source is computed on device on the JPL DE442s chain, with the finders registered in
// `defaultEventFinders()`, so a later event plan extends one list and the declared coverage follows.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../data/jpl_event_source.dart';
import '../../domain/services/i_celestial_event_source.dart';

/// The app's celestial event source: a [JplEventSource] over the shared bundled kernel and the registered
/// finders. Tests override this provider with a scripted [ICelestialEventSource].
final Provider<ICelestialEventSource> celestialEventSourceProvider =
    Provider<ICelestialEventSource>(
  (Ref ref) => JplEventSource(
    loadKernel: BundledKernel.shared,
    finders: defaultEventFinders(),
  ),
);
