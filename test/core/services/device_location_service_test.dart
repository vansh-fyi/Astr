import 'dart:async';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/device_location_service.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:geolocator/geolocator.dart';

class FakeGeolocator extends GeolocatorPlatform {
  bool enabled = true;
  Exception? checkError;
  LocationPermission permission = LocationPermission.whileInUse;
  Completer<LocationPermission>? prompt;
  final List<String> calls = <String>[];
  @override
  Future<bool> isLocationServiceEnabled() async {
    calls.add('services');
    if (checkError != null) throw checkError!;
    return enabled;
  }

  @override
  Future<LocationPermission> checkPermission() async {
    calls.add('check');
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() {
    calls.add('prompt');
    return prompt?.future ?? Future<LocationPermission>.value(permission);
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    calls.add('position');
    return Future<Position>.delayed(
        locationSettings!.timeLimit!, () => throw TimeoutException('No fix'));
  }
}

void main() {
  late GeolocatorPlatform original;
  late FakeGeolocator platform;
  setUp(() {
    original = GeolocatorPlatform.instance;
    platform = FakeGeolocator();
    GeolocatorPlatform.instance = platform;
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  test('platform service-check failure is returned as unavailable', () async {
    platform.checkError = Exception('provider failed');
    Object? failure;
    try {
      final Either<Failure, GeoLocation> result =
          await DeviceLocationService().getCurrentLocation();
      failure = result.getLeft().toNullable();
    } catch (error) {
      failure = error;
    }
    expect(failure, isA<LocationFailure>(),
        reason:
            'Unexpected platform failure must be a typed unavailable result');
    expect(platform.calls, <String>['services']);
  });

  testWidgets('permission prompt is outside the ten-second acquisition budget',
      (WidgetTester tester) async {
    platform
      ..permission = LocationPermission.denied
      ..prompt = Completer<LocationPermission>();
    Failure? failure;
    final List<bool> promptStates = <bool>[];
    unawaited(DeviceLocationService(
            onPermissionPromptChanged: ({required bool active}) =>
                promptStates.add(active))
        .getCurrentLocation()
        .then((Either<Failure, GeoLocation> value) {
      failure = value.getLeft().toNullable();
    }));
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    expect(failure, isNull);
    expect(promptStates, <bool>[true]);
    expect(platform.calls, <String>['services', 'check', 'prompt']);
    platform.prompt!.complete(LocationPermission.whileInUse);
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    expect(failure, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(failure, isA<TimeoutFailure>());
    expect(platform.calls.last, 'position');
    expect(promptStates, <bool>[true, false]);
  });

  test('disabled services have a distinct failure and never request permission',
      () async {
    platform.enabled = false;
    final Either<Failure, GeoLocation> result =
        await DeviceLocationService().getCurrentLocation();
    expect(
        result.getLeft().toNullable(), isA<LocationServicesDisabledFailure>());
    expect(platform.calls, <String>['services']);
  });

  test('overlapping acquisitions share the OS prompt and release it afterward',
      () async {
    platform
      ..permission = LocationPermission.denied
      ..prompt = Completer<LocationPermission>();
    final DeviceLocationService service = DeviceLocationService();
    final Future<Either<Failure, GeoLocation>> first =
        service.getCurrentLocation();
    await Future<void>.delayed(Duration.zero);
    final Future<Either<Failure, GeoLocation>> second =
        service.getCurrentLocation();
    expect(second, same(first));
    platform.prompt!.complete(LocationPermission.denied);
    expect((await second).getLeft().toNullable(), isA<PermissionFailure>());
    expect(platform.calls, <String>['services', 'check', 'prompt']);
    platform.enabled = false;
    expect((await service.getCurrentLocation()).getLeft().toNullable(),
        isA<LocationServicesDisabledFailure>());
  });

  test('denied-forever retains the permission cause without starting GPS',
      () async {
    platform.permission = LocationPermission.deniedForever;
    final Either<Failure, GeoLocation> result =
        await DeviceLocationService().getCurrentLocation();
    final Failure failure = result.getLeft().toNullable()!;
    expect(failure, isA<PermissionFailure>());
    expect((failure as PermissionFailure).permanentlyDenied, isTrue);
    expect(platform.calls, <String>['services', 'check']);
  });
}
