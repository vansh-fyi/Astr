import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:fpdart/fpdart.dart';
import 'package:astr/features/data_layer/providers/cached_zone_repository_provider.dart';
import 'package:astr/features/data_layer/services/h3_service.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/domain/services/smart_launch_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'smart_launch_provider.g.dart';

/// Provider for [SmartLaunchController].
///
/// Creates the controller with dependencies injected from other providers.
/// All dependencies are synchronous — no async waiting required.
@riverpod
SmartLaunchController smartLaunchController(SmartLaunchControllerRef ref) {
  final locationService = _SharedObserverLocationService(ref);
  final h3Service = ref.watch(h3ServiceProvider);
  final zoneRepository = ref.watch(cachedZoneRepositoryProvider);

  return SmartLaunchController(
    locationService: locationService,
    h3Service: h3Service,
    zoneRepository: zoneRepository,
  );
}

/// Provider that executes the smart launch sequence.
///
/// This provider runs the launch controller and returns the result.
/// It's a FutureProvider so it can be watched and will update when complete.
///
/// **Usage in InitializationProvider:**
/// ```dart
/// // Trigger launch in background (don't await)
/// ref.read(launchResultProvider.future);
/// ```
///
/// **Usage in Router:**
/// ```dart
/// final launchAsync = ref.watch(launchResultProvider);
/// launchAsync.whenData((result) {
///   // Handle navigation based on result
/// });
/// ```
@riverpod
Future<LaunchResult> launchResult(LaunchResultRef ref) async {
  // Controller is ready immediately (all sync dependencies)
  final controller = ref.watch(smartLaunchControllerProvider);

  // Execute launch sequence
  return await controller.executeLaunch();
}

class _SharedObserverLocationService implements ILocationService {
  _SharedObserverLocationService(this.ref);
  final Ref ref;
  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() async {
    try {
      final context = await ref.read(astrContextProvider.future);
      return Right(context.location);
    } on LocationSelectionRequired catch (error) {
      return Left(error.failure);
    } catch (_) {
      return const Left<Failure, GeoLocation>(LocationFailure('Current location is unavailable.'));
    }
  }
}
