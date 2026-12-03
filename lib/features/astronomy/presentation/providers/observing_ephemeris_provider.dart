import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/jpl_observing_ephemeris.dart';
import '../../domain/services/i_observing_ephemeris.dart';

/// Observing operations (curves, rise/set, the observing night) on the
/// bundled JPL DE442s kernel. See docs/astronomy-replacement.md.
final Provider<JplObservingEphemeris> jplObservingEphemerisProvider =
    Provider<JplObservingEphemeris>((Ref ref) => JplObservingEphemeris());

final Provider<IObservingEphemeris> observingEphemerisProvider =
    Provider<IObservingEphemeris>((Ref ref) => ref.watch(jplObservingEphemerisProvider));

final Provider<IQualifiedObservingEphemeris> qualifiedObservingEphemerisProvider =
    Provider<IQualifiedObservingEphemeris>((Ref ref) => ref.watch(jplObservingEphemerisProvider));
