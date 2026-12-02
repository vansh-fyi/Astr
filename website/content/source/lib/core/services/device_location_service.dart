import 'dart:async';

import 'package:fpdart/fpdart.dart';
import 'package:geolocator/geolocator.dart';

import '../../features/context/domain/entities/geo_location.dart';
import '../error/failure.dart';
import 'i_location_service.dart';

/// Platform boundary kept injectable without changing ILocationService callers.
abstract interface class LocationPlatform {
  Future<bool> isLocationServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position> getCurrentPosition(LocationSettings settings);
}

class GeolocatorLocationPlatform implements LocationPlatform {
  const GeolocatorLocationPlatform();
  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      Geolocator.getCurrentPosition(locationSettings: settings);
}

class DeviceLocationService implements ILocationService {
  DeviceLocationService({
    this.timeoutDuration = const Duration(seconds: 10),
    this.platform = const GeolocatorLocationPlatform(),
    this.onPermissionPromptChanged,
  });

  final Duration timeoutDuration;
  final LocationPlatform platform;

  /// True immediately before the OS prompt, false in finally after it resolves.
  /// The lifecycle owner can attach its interruption lease to this boundary.
  final void Function({required bool active})? onPermissionPromptChanged;

  Future<Either<Failure, GeoLocation>>? _inFlight;

  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() =>
      _inFlight ??= _acquire().whenComplete(() => _inFlight = null);

  Future<Either<Failure, GeoLocation>> _acquire() async {
    try {
      if (!await platform.isLocationServiceEnabled()) {
        return const Left<Failure, GeoLocation>(
            LocationServicesDisabledFailure());
      }
      LocationPermission permission = await platform.checkPermission();
      if (permission == LocationPermission.denied) {
        onPermissionPromptChanged?.call(active: true);
        try {
          permission = await platform.requestPermission();
        } finally {
          onPermissionPromptChanged?.call(active: false);
        }
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        return Left<Failure, GeoLocation>(PermissionFailure(
            'Location access is off for Astr.',
            permanentlyDenied: permission == LocationPermission.deniedForever));
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return const Left<Failure, GeoLocation>(
            LocationFailure('Current location is unavailable.'));
      }
      // The position budget begins after the permission future, never around it.
      // An outer timeout competes with the native Android acquisition timeout.
      final Position position = await platform.getCurrentPosition(
        LocationSettings(
            accuracy: LocationAccuracy.high, timeLimit: timeoutDuration),
      );
      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          position.latitude.abs() > 90 ||
          position.longitude.abs() > 180) {
        return const Left<Failure, GeoLocation>(
            LocationFailure('Current location is unavailable.'));
      }
      return Right<Failure, GeoLocation>(GeoLocation(
          latitude: position.latitude, longitude: position.longitude));
    } on LocationServiceDisabledException {
      return const Left<Failure, GeoLocation>(
          LocationServicesDisabledFailure());
    } on PermissionDeniedException {
      return const Left<Failure, GeoLocation>(
          PermissionFailure('Location access is off for Astr.'));
    } on TimeoutException {
      return const Left<Failure, GeoLocation>(
          TimeoutFailure('Couldn’t find your location.'));
    } catch (error) {
      // Some native Geolocator adapters expose their time-limit error as text.
      final String message = error.toString().toLowerCase();
      if (message.contains('timelimit') || message.contains('timeout')) {
        return const Left<Failure, GeoLocation>(
            TimeoutFailure('Couldn’t find your location.'));
      }
      return const Left<Failure, GeoLocation>(
          LocationFailure('Current location is unavailable.'));
    }
  }
}
