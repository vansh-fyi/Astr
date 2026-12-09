import 'dart:async';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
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
      visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4');
  const LightPollution zoneOne = LightPollution(
      visibilityIndex: 1, artificialRatio: 0, radiance: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');

  test('B can load while A is pending; late A cannot replace B or its reason', () async {
    final ZoneMock source = ZoneMock();
    final Completer<DataEnvelope<LightPollution>> first = Completer<DataEnvelope<LightPollution>>();
    when(() => source.getLightPollutionData(a)).thenAnswer((_) => first.future);
    // B's cell is absent from the zone table: it arrives as the Zone 1 payload.
    when(() => source.getLightPollutionData(b)).thenAnswer(
        (_) async => const DataEnvelope<LightPollution>(availability: Availability.available, payload: zoneOne));
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    final Future<void> old = notifier.fetchData(a);
    await notifier.fetchData(b);
    first.complete(const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured));
    await old;
    expect(notifier.state.lightPollution, zoneOne);
    expect(notifier.state.availability, Availability.available);
    expect(notifier.state.location, b);
    expect(notifier.state.guidanceFor(b).usable, isTrue);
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

  test('a state settled for A is pending for B, never used as B', () async {
    final ZoneMock source = ZoneMock();
    when(() => source.getLightPollutionData(a)).thenAnswer(
        (_) async => const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured));
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    await notifier.fetchData(a);
    expect(notifier.state.guidanceFor(a).usable, isTrue);
    expect(notifier.state.guidanceFor(b).pending, isTrue);
    expect(notifier.state.guidanceFor(b).usable, isFalse);
  });

  test('Retry keeps the limitation while in flight, then recovery clears the old error and reason', () async {
    final ZoneMock source = ZoneMock();
    final Completer<DataEnvelope<LightPollution>> retried = Completer<DataEnvelope<LightPollution>>();
    int calls = 0;
    when(() => source.getLightPollutionData(a)).thenAnswer((_) {
      calls++;
      return calls == 1
          ? Future<DataEnvelope<LightPollution>>.value(
              const DataEnvelope<LightPollution>.failed(FailureReason.offline, message: 'Zone request failed'))
          : retried.future;
    });
    final VisibilityNotifier notifier = VisibilityNotifier(source);
    addTearDown(notifier.dispose);
    await notifier.fetchData(a);
    expect(notifier.state.error, isNotNull);
    expect(notifier.state.guidanceFor(a).limit,
        const InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true));

    final Future<void> retry = notifier.retry();
    expect(notifier.state.isLoading, isFalse);
    expect(notifier.state.guidanceFor(a).limit, isNotNull);
    retried.complete(const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured));
    await retry;
    expect(notifier.state.lightPollution, measured);
    expect(notifier.state.error, isNull);
    expect(notifier.state.reason, isNull);
    expect(notifier.state.guidanceFor(a).usable, isTrue);
  });

  group('zone guidance for every availability', () {
    // (case, envelope, usable, limitation, retryable)
    final List<(String, DataEnvelope<LightPollution>, bool, InputLimitation?, bool)> table =
        <(String, DataEnvelope<LightPollution>, bool, InputLimitation?, bool)>[
      ('measured', const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured), true, null, false),
      ('partial measurement', const DataEnvelope<LightPollution>(availability: Availability.partial, payload: measured), true, null, false),
      ('compatible stale measurement',
          const DataEnvelope<LightPollution>(availability: Availability.stale, payload: measured, reason: FailureReason.offline),
          true, null, false),
      ('measured, not persisted',
          const DataEnvelope<LightPollution>(
              availability: Availability.available, payload: measured, reason: FailureReason.persistenceFailure),
          true, null, false),
      ('absent cell: the Zone 1 payload', const DataEnvelope<LightPollution>(availability: Availability.available, payload: zoneOne),
          true, null, false),
      ('generic missing-coverage envelope (shared enum)', const DataEnvelope<LightPollution>(availability: Availability.missingCoverage),
          false, InputLimitation.unsupported, false),
      ('confirmed absence', const DataEnvelope<LightPollution>(availability: Availability.confirmedAbsence), false,
          InputLimitation.unsupported, false),
      ('unsupported request', const DataEnvelope<LightPollution>.failed(FailureReason.unsupportedRequest), false,
          InputLimitation.unsupported, false),
      ('corrupt cache', const DataEnvelope<LightPollution>(availability: Availability.corrupt), false, InputLimitation.corrupt, true),
      for (final FailureReason reason in <FailureReason>[
        FailureReason.offline,
        FailureReason.timeout,
        FailureReason.rateLimited,
        FailureReason.providerUnavailable,
        FailureReason.malformedResponse,
      ])
        ('failed: ${reason.name}', DataEnvelope<LightPollution>.failed(reason), false, InputLimitation.retrievalFailed, true),
      ('denied', const DataEnvelope<LightPollution>.failed(FailureReason.denied), false, InputLimitation.retrievalFailed, false),
      ('available without a valid measurement',
          DataEnvelope<LightPollution>(availability: Availability.available, payload: LightPollution.unknown()), false,
          InputLimitation.invalidValues, true),
    ];
    for (final (String name, DataEnvelope<LightPollution> envelope, bool usable, InputLimitation? why, bool retryable) in table) {
      test(name, () async {
        final ZoneMock source = ZoneMock();
        when(() => source.getLightPollutionData(a)).thenAnswer((_) async => envelope);
        final VisibilityNotifier notifier = VisibilityNotifier(source);
        addTearDown(notifier.dispose);
        await notifier.fetchData(a);
        final ZoneGuidance guidance = notifier.state.guidanceFor(a);
        expect(guidance.usable, usable, reason: name);
        expect(guidance.limit?.limitation, why);
        expect(guidance.limit?.retryable ?? false, retryable);
        // A withheld zone carries no measurement.
        if (!usable) expect(notifier.state.lightPollution.isAvailable, isFalse);
      });
    }
  });
}
