import 'dart:async';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class ZoneMock extends Mock implements ILightPollutionService {}

void main() {
  test('B can load while A is pending; late A cannot replace B or its error',
      () async {
    final ZoneMock source = ZoneMock();
    const GeoLocation a = GeoLocation(latitude: 1, longitude: 2);
    const GeoLocation b = GeoLocation(latitude: 3, longitude: 4);
    final Completer<Either<Failure, LightPollution>> first =
        Completer<Either<Failure, LightPollution>>();
    when(() => source.getLightPollution(a)).thenAnswer((_) => first.future);
    when(() => source.getLightPollution(b))
        .thenAnswer((_) async => const Left(ServerFailure('Unavailable')));
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    final Future<void> old = notifier.fetchData(a);
    await notifier.fetchData(b);
    first.complete(const Right(LightPollution(
        visibilityIndex: 1,
        brightnessRatio: 0,
        mpsas: 22,
        source: LightPollutionSource.precise,
        zone: '1')));
    await old;
    expect(notifier.state.lightPollution.isAvailable, isFalse);
    expect(notifier.state.error, 'Unavailable');
  });
}
