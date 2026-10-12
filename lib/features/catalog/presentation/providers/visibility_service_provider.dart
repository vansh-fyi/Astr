import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../data/services/visibility_service_impl.dart';
import '../../domain/services/i_visibility_service.dart';

final Provider<IVisibilityService> visibilityServiceProvider = Provider<IVisibilityService>((ProviderRef<IVisibilityService> ref) {
  final IObservingEphemeris astronomyService = ref.read(observingEphemerisProvider);
  return VisibilityServiceImpl(astronomyService);
});
