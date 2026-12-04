import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/jpl_observing_ephemeris.dart';
import '../../domain/services/i_observing_ephemeris.dart';

/// Observing operations (curves, rise/set, the observing night) on the
/// bundled JPL DE442s kernel. See docs/astronomy-replacement.md.
final Provider<JplObservingEphemeris> jplObservingEphemerisProvider =
    Provider<JplObservingEphemeris>((Ref ref) => JplObservingEphemeris());

/// The one typed observing provider. Startup loads its kernel and every
/// feature caller reads the same JPL instance, so one load serves both.
final Provider<IObservingEphemeris> observingEphemerisProvider =
    Provider<IObservingEphemeris>((Ref ref) => ref.watch(jplObservingEphemerisProvider));

/// The same provider as [observingEphemerisProvider] under the name the
/// migrated callers use. Overriding either name overrides both.
final Provider<IQualifiedObservingEphemeris> qualifiedObservingEphemerisProvider = observingEphemerisProvider;
