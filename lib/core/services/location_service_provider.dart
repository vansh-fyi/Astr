import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/context/presentation/providers/observer_lifecycle_provider.dart';
import 'device_location_service.dart';
import 'i_location_service.dart';

/// The OS permission prompt is an interruption owned by the shared lifecycle
/// controller, so answering it is never mistaken for a genuine return.
final Provider<ILocationService> locationServiceProvider =
    Provider<ILocationService>((Ref ref) {
  return DeviceLocationService(
      onPermissionPromptChanged:
          ref.watch(observerLifecycleProvider).permissionPromptChanged);
});
