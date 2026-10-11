import 'dart:async';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class ZoneMock extends Mock implements ILightPollutionService {}

void main() {
  const GeoLocation a = GeoLocation(latitude: 1, longitude: 2);
  const GeoLocation b = GeoLocation(latitude: 3, longitude: 4);
  const LightPollution measured = LightPollution(
      visibilityIndex: 1, brightnessRatio: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');

  test('B can load while A is pending; late A cannot replace B or its reason', () async {
    final ZoneMock source = ZoneMock();
    final Completer<DataEnvelope<LightPollution>> first = Completer<DataEnvelope<LightPollution>>();
    when(() => source.getLightPollutionData(a)).thenAnswer((_) => first.future);
    when(() => source.getLightPollutionData(b))
        .thenAnswer((_) async => const DataEnvelope<LightPollution>(availability: Availability.missingCoverage));
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    final Future<void> old = notifier.fetchData(a);
    await notifier.fetchData(b);
    first.complete(const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured));
    await old;
    expect(notifier.state.lightPollution.isAvailable, isFalse);
    expect(notifier.state.availability, Availability.missingCoverage);
  });

  test('stale data is kept with its availability and reason', () async {
    final ZoneMock source = ZoneMock();
    when(() => source.getLightPollutionData(a)).thenAnswer((_) async => const DataEnvelope<LightPollution>(
        availability: Availability.stale, payload: measured, reason: FailureReason.offline));
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    await notifier.fetchData(a);
    expect(notifier.state.lightPollution, measured);
    expect(notifier.state.availability, Availability.stale);
    expect(notifier.state.reason, FailureReason.offline);
  });
}
