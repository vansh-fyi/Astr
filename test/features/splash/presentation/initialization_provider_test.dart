// Startup readiness from real work (D-12-D-15, S1). The startup stage names
// only the work running now: Loading sky data while the bundled ephemeris
// kernel loads, Finding your location while the shared observer acquires.
// Startup is usable as soon as the selection is terminal, resolved or a
// fallback choice, without waiting for sky data, the zone warm-up or any
// animation. The OS permission prompt adds no startup timeout: only the
// acquisition's own outcome ends it. An ephemeris failure is recorded as a
// limitation and never blocks. Usable latches, so later refreshes cannot send
// startup back. Startup loads the kernel through the one typed observing
// provider (11-07), the same instance every astronomy caller reads.
// ignore_for_file: cascade_invocations
import 'dart:async';

import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz;

const GeoLocation _here =
    GeoLocation(latitude: 51.48, longitude: 0, name: 'Greenwich');

/// Each acquisition waits for the test to answer it.
class _Gps implements ILocationService {
  final List<Completer<Either<Failure, GeoLocation>>> calls =
      <Completer<Either<Failure, GeoLocation>>>[];

  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() {
    final Completer<Either<Failure, GeoLocation>> call =
        Completer<Either<Failure, GeoLocation>>();
    calls.add(call);
    return call.future;
  }

  void answer(Either<Failure, GeoLocation> result) => calls.last.complete(result);
}

/// The kernel load waits for the test; the typed operations are unused here.
class _Ephemeris implements IObservingEphemeris {
  final Completer<void> load = Completer<void>();
  int inits = 0;

  @override
  Future<void> init() {
    inits++;
    return load.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _Geocoder implements IGeocodingRepository {
  @override
  Future<Either<Failure, String>> getPlaceName(double lat, double lon) async =>
      const Left<Failure, String>(ServerFailure('offline'));

  @override
  Future<Either<Failure, List<GeoLocation>>> searchLocations(
          String query) async =>
      const Right<Failure, List<GeoLocation>>(<GeoLocation>[]);
}

class _Store implements LastLocationStore {
  @override
  LastLocation? read() => null;

  @override
  Future<void> write(LastLocation value) async {}
}

void main() {
  tz.initializeTimeZones();
  late _Gps gps;
  late _Ephemeris ephemeris;
  late Completer<LaunchResult> warmUp;
  late ProviderContainer container;

  /// [featureName] overrides the ephemeris under the name the astronomy
  /// callers use instead of the startup name.
  ProviderContainer create({bool featureName = false}) => ProviderContainer(overrides: <Override>[
        locationServiceProvider.overrideWithValue(gps),
        (featureName ? qualifiedObservingEphemerisProvider : observingEphemerisProvider).overrideWithValue(ephemeris),
        geocodingRepositoryProvider.overrideWithValue(_Geocoder()),
        lastLocationStoreProvider.overrideWithValue(_Store()),
        observerClockProvider
            .overrideWithValue(() => DateTime.utc(2026, 11, 2, 20)),
        // The zone warm-up never finishes in these tests.
        launchResultProvider.overrideWith((Ref ref) => warmUp.future),
      ]);

  setUp(() {
    gps = _Gps();
    ephemeris = _Ephemeris();
    warmUp = Completer<LaunchResult>();
    container = create();
  });
  tearDown(() => container.dispose());

  StartupState read() => container.read(initializationNotifierProvider);

  test('names Loading sky data while the kernel loads, then Finding your location',
      () async {
    container.listen(initializationNotifierProvider, (_, __) {});
    expect(read().usable, isFalse);
    expect(read().stage, StartupStage.loadingSkyData);
    expect(read().status, 'Loading sky data');

    ephemeris.load.complete();
    await pumpEventQueue();
    expect(read().usable, isFalse);
    expect(read().stage, StartupStage.findingLocation);
    expect(read().status, 'Finding your location');
  });

  test('is usable once the selection resolves, without waiting for sky data',
      () async {
    container.listen(initializationNotifierProvider, (_, __) {});
    gps.answer(const Right<Failure, GeoLocation>(_here));
    await pumpEventQueue();
    expect(read().usable, isTrue);
    expect(read().status, isNull);
    expect(ephemeris.load.isCompleted, isFalse);
    expect(warmUp.isCompleted, isFalse);
  });

  for (final Failure failure in <Failure>[
    const PermissionFailure('Location access is off for Astr.'),
    const TimeoutFailure('Couldn’t find your location.'),
    const LocationServicesDisabledFailure(),
  ]) {
    test(
        '${failure.runtimeType} reaches the fallback choice and opens the app',
        () async {
      container.listen(initializationNotifierProvider, (_, __) {});
      ephemeris.load.complete();
      gps.answer(Left<Failure, GeoLocation>(failure));
      await pumpEventQueue();
      expect(read().usable, isTrue);
      expect(container.read(observerAcquisitionProvider).phase,
          ObserverAcquisitionPhase.fallbackChoiceRequired);
    });
  }

  test('a sky data failure is a limitation, never a block', () async {
    container.listen(initializationNotifierProvider, (_, __) {});
    ephemeris.load.completeError(StateError('kernel missing'));
    await pumpEventQueue();
    expect(read().stage, StartupStage.findingLocation);
    expect(read().limitations, <StartupLimitation>{StartupLimitation.skyData});
    expect(read().failed, isFalse);
    gps.answer(const Right<Failure, GeoLocation>(_here));
    await pumpEventQueue();
    expect(read().usable, isTrue);
    expect(read().limitations, <StartupLimitation>{StartupLimitation.skyData});
  });

  test('loads the kernel through the one typed provider the astronomy callers read', () async {
    container.dispose();
    container = create(featureName: true);
    container.listen(initializationNotifierProvider, (_, __) {});
    expect(container.read(observingEphemerisProvider), same(ephemeris));
    expect(container.read(qualifiedObservingEphemerisProvider), same(ephemeris));
    expect(ephemeris.inits, 1, reason: 'no second JPL instance is loaded for startup');
    expect(read().stage, StartupStage.loadingSkyData);

    ephemeris.load.complete();
    await pumpEventQueue();
    expect(read().stage, StartupStage.findingLocation);
    expect(read().limitations, isEmpty);
  });

  test('starts its work once, however often it is read', () async {
    container.listen(initializationNotifierProvider, (_, __) {});
    read();
    read();
    await pumpEventQueue();
    expect(ephemeris.inits, 1);
    expect(gps.calls, hasLength(1));
  });

  test('usable latches: a later location refresh never sends startup back',
      () async {
    container.listen(initializationNotifierProvider, (_, __) {});
    ephemeris.load.complete();
    gps.answer(const Right<Failure, GeoLocation>(_here));
    await pumpEventQueue();
    expect(read().usable, isTrue);

    unawaited(container.read(astrContextProvider.notifier).refreshLocation());
    await pumpEventQueue();
    expect(container.read(observerAcquisitionProvider).phase,
        ObserverAcquisitionPhase.acquiring);
    expect(read().usable, isTrue);
    expect(read().status, isNull);
  });

  testWidgets('a long permission prompt adds no startup timeout or fallback',
      (WidgetTester tester) async {
    // Fresh fakes inside the fake-time zone, so their futures follow it.
    container.dispose();
    gps = _Gps();
    ephemeris = _Ephemeris();
    warmUp = Completer<LaunchResult>();
    container = create();
    container.listen(initializationNotifierProvider, (_, __) {});
    ephemeris.load.complete();
    await tester.pump();
    // An unanswered OS prompt holds the acquisition open; startup only waits.
    await tester.pump(const Duration(seconds: 45));
    expect(read().usable, isFalse);
    expect(read().stage, StartupStage.findingLocation);
    expect(container.read(observerAcquisitionProvider).phase,
        ObserverAcquisitionPhase.acquiring);

    gps.answer(const Left<Failure, GeoLocation>(
        PermissionFailure('Location access is off for Astr.')));
    await tester.pump();
    expect(read().usable, isTrue);
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
    container = create();
  });
}
