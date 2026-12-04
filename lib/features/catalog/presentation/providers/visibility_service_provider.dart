import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../data/services/visibility_service_impl.dart';
import '../../domain/services/i_visibility_service.dart';

final Provider<IVisibilityService> visibilityServiceProvider =
    Provider<IVisibilityService>((Ref ref) {
  return VisibilityServiceImpl(
    ref.watch(qualifiedObservingEphemerisProvider),
    ref.watch(astroEngineProvider),
  );
});
