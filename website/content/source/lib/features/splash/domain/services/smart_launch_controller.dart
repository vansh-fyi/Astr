import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/features/data_layer/repositories/cached_zone_repository.dart';
import 'package:astr/features/data_layer/services/h3_service.dart';
import 'package:flutter/foundation.dart';

import '../entities/launch_result.dart';

/// Orchestrates the "Zero-Click" launch flow: Auto-detect → Resolve H3 → Pre-fetch data
///
/// This controller implements the smart launch sequence from Epic 4 Story 4.1:
/// 1. Get current GPS location (with 10s timeout - NFR-10)
/// 2. Resolve H3 index at resolution 8
/// 3. Pre-fetch zone data via remote API (Bortle, SQM, Ratio)
/// 4. Return the launch result (not used for navigation)
///
/// **Failure Modes:**
/// - GPS timeout → LaunchTimeout
/// - Permission denied → LaunchPermissionDenied
/// - Service disabled → LaunchServiceDisabled
/// - Zone data failure → LaunchSuccess with unavailable zone data (GPS succeeded)
///
/// The result is diagnostic only. Startup readiness and routing follow the
/// shared observer, and the shell shows the location recovery; nothing
/// navigates or shows a toast on this result.
class SmartLaunchController {
  SmartLaunchController({
    required ILocationService locationService,
    required H3Service h3Service,
    required CachedZoneRepository zoneRepository,
  })  : _locationService = locationService,
        _h3Service = h3Service,
        _zoneRepository = zoneRepository;

  final ILocationService _locationService;
  final H3Service _h3Service;
  final CachedZoneRepository _zoneRepository;

  /// Execute smart launch: Auto-detect → Resolve H3 → Pre-fetch data
  ///
  /// Returns the [LaunchResult]; the zone pre-fetch is its useful effect.
  ///
  /// **Success Path:**
  /// - Location obtained within 10s
  /// - H3 index calculated
  /// - Zone data retrieved
  /// - Returns [LaunchSuccess] with pre-loaded data
  ///
  /// **Failure Paths:**
  /// - GPS timeout → [LaunchTimeout]
  /// - Permission denied → [LaunchPermissionDenied]
  /// - Service disabled → [LaunchServiceDisabled]
  /// - Zone data error → [LaunchSuccess] with unavailable zone data (GPS still succeeded)
  Future<LaunchResult> executeLaunch() async {
    // Step 1: Get current location (with 10s timeout - NFR-10)
    debugPrint('[SmartLaunchController] Starting launch sequence...');
    final locationResult = await _locationService.getCurrentLocation();

    return locationResult.fold(
      (failure) {
        // Handle specific failure types
        if (failure is TimeoutFailure) {
          // NFR-10: GPS timeout → Dashboard with toast
          debugPrint('[SmartLaunchController] GPS timeout');
          return const LaunchTimeout();
        }

        if (failure is PermissionFailure) {
          // Permission denied → Manual entry screen
          debugPrint('[SmartLaunchController] Permission denied');
          return LaunchPermissionDenied(permanentlyDenied: failure.permanentlyDenied);
        }

        if (failure is LocationServicesDisabledFailure) {
          debugPrint('[SmartLaunchController] Location services disabled');
          return const LaunchServiceDisabled();
        }
        debugPrint('[SmartLaunchController] Location unavailable');
        return LaunchLocationUnavailable(failure);
      },
      (location) async {
        debugPrint('[SmartLaunchController] Location obtained');

        // Step 2: Resolve H3 index (Epic 1 Story 1.3)
        try {
          final h3Index = _h3Service.latLonToH3(
            location.latitude,
            location.longitude,
            8, // PRD: Resolution 8
          );

          // Step 3: Pre-fetch zone data via remote API (Bortle, SQM, Ratio)
          try {
            final zoneData = await _zoneRepository.getZoneData(h3Index);

            // SUCCESS: All data resolved
            debugPrint('[SmartLaunchController] Launch success - Bortle ${zoneData.astrZone}');
            return LaunchSuccess(
              location: location,
              h3Index: h3Index.toString(),
              zoneData: zoneData,
            );
          } catch (e) {
            // Zone data fetch failed (network outage, timeout, etc.) but GPS succeeded.
            // Return success with unavailable zone data so no misleading GPS error
            // toast is shown — the user's location was resolved correctly.
            debugPrint('[SmartLaunchController] Zone data fetch failed: $e');
            return LaunchSuccess(
              location: location,
              h3Index: h3Index.toString(),
              zoneData: null,
            );
          }
        } catch (e) {
          // H3 calculation error (edge cases: poles, invalid coords)
          debugPrint('[SmartLaunchController] H3 calculation error: $e');
          return const LaunchLocationUnavailable(
              LocationFailure('Sky data could not be prepared for this location.'));
        }
      },
    );
  }
}
