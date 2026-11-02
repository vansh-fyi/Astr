// ObjectDetailNotifier keeps the repository's envelope, so a seed miss, a
// transport failure and unreadable data stay different outcomes, and it owns
// its requests: a late answer from an earlier request, or a disposed notifier,
// never overwrites a newer result, and a successful retry clears the error.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

class _NoRef extends Fake implements Ref {}

/// Every getObjectData call waits until the test answers it.
class ScriptedCatalog implements ICatalogRepository {
  final Map<String, List<Completer<DataEnvelope<CelestialObject>>>> calls =
      <String, List<Completer<DataEnvelope<CelestialObject>>>>{};

  int callsFor(String id) => calls[id]?.length ?? 0;

  void answer(String id, int call, DataEnvelope<CelestialObject> envelope) =>
      calls[id]![call].complete(envelope);

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) {
    final Completer<DataEnvelope<CelestialObject>> completer =
        Completer<DataEnvelope<CelestialObject>>();
    (calls[id] ??= <Completer<DataEnvelope<CelestialObject>>>[]).add(completer);
    return completer.future;
  }

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) =>
      throw UnimplementedError('the notifier reads getObjectData');

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() =>
      throw UnimplementedError();

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
          CelestialType type) =>
      throw UnimplementedError();
}

const CelestialObject mars = CelestialObject(
    id: 'mars',
    name: 'Mars',
    type: CelestialType.planet,
    iconPath: 'assets/icons/planets/mars.png',
    magnitude: -2.9,
    ephemerisId: 4);
const CelestialObject venus = CelestialObject(
    id: 'venus',
    name: 'Venus',
    type: CelestialType.planet,
    iconPath: 'assets/icons/planets/venus.png',
    magnitude: -4.6,
    ephemerisId: 2);

DataEnvelope<CelestialObject> found(CelestialObject o) =>
    DataEnvelope<CelestialObject>(availability: Availability.available, payload: o);

const DataEnvelope<CelestialObject> offline = DataEnvelope<CelestialObject>.failed(
    FailureReason.offline,
    message: 'No connection');

Future<void> settle() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ScriptedCatalog catalog;

  setUp(() => catalog = ScriptedCatalog());

  ObjectDetailNotifier notifierFor(String id) =>
      ObjectDetailNotifier(catalog, _NoRef(), id);

  group('ObjectDetailNotifier', () {
    test('starts loading and asks the repository once', () {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      expect(notifier.state.isLoading, isTrue);
      expect(notifier.state.object, isNull);
      expect(catalog.callsFor('mars'), 1);
    });

    test('keeps the envelope of a successful lookup', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      catalog.answer('mars', 0, found(mars));
      await settle();
      expect(notifier.state.object, mars);
      expect(notifier.state.envelope?.availability, Availability.available);
      expect(notifier.state.isLoading, isFalse);
      expect(notifier.state.error, isNull);
    });

    test('a seed miss stays missing coverage, not a failure or an absence', () async {
      final ObjectDetailNotifier notifier = notifierFor('hd-1');
      catalog.answer('hd-1', 0, const DataEnvelope<CelestialObject>(
          availability: Availability.missingCoverage, message: 'Object not found: hd-1'));
      await settle();
      expect(notifier.state.object, isNull);
      expect(notifier.state.envelope?.availability, Availability.missingCoverage);
      expect(notifier.state.isLoading, isFalse);
      expect(notifier.state.error, 'Object not found: hd-1');
      expect(notifier.state.retryable, isFalse, reason: 'a miss is an answer, not an outage');
    });

    test('evidence-backed absence is its own outcome', () async {
      final ObjectDetailNotifier notifier = notifierFor('x');
      catalog.answer('x', 0, const DataEnvelope<CelestialObject>(availability: Availability.confirmedAbsence));
      await settle();
      expect(notifier.state.envelope?.availability, Availability.confirmedAbsence);
      expect(notifier.state.retryable, isFalse);
    });

    test('transport failure and unreadable data keep their reasons and can be retried', () async {
      final ObjectDetailNotifier down = notifierFor('mars');
      catalog.answer('mars', 0, offline);
      final ObjectDetailNotifier broken = notifierFor('venus');
      catalog.answer('venus', 0, const DataEnvelope<CelestialObject>(
          availability: Availability.corrupt, reason: FailureReason.malformedResponse, message: 'bad row'));
      await settle();
      expect(down.state.envelope?.availability, Availability.unavailable);
      expect(down.state.envelope?.reason, FailureReason.offline);
      expect(down.state.error, 'No connection');
      expect(down.state.retryable, isTrue);
      expect(broken.state.envelope?.availability, Availability.corrupt);
      expect(broken.state.retryable, isTrue);
    });

    test('a request that throws is a failure, never a hang', () async {
      final ObjectDetailNotifier notifier = ObjectDetailNotifier(_ThrowingCatalog(), _NoRef(), 'mars');
      await settle();
      expect(notifier.state.isLoading, isFalse);
      expect(notifier.state.envelope?.availability, Availability.unavailable);
      expect(notifier.state.error, isNotNull);
    });

    test('a successful retry clears the earlier error and reason', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      catalog.answer('mars', 0, offline);
      await settle();
      expect(notifier.state.error, isNotNull);

      final Future<void> retry = notifier.loadObject();
      expect(notifier.state.isLoading, isTrue);
      catalog.answer('mars', 1, found(mars));
      await retry;
      expect(notifier.state.object, mars);
      expect(notifier.state.error, isNull);
      expect(notifier.state.envelope?.reason, isNull);
      expect(notifier.state.envelope?.availability, Availability.available);
      expect(notifier.state.isLoading, isFalse);
    });

    test('a failed retry keeps the object facts that are already usable', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      catalog.answer('mars', 0, found(mars));
      await settle();
      final Future<void> retry = notifier.loadObject();
      catalog.answer('mars', 1, offline);
      await retry;
      expect(notifier.state.object, mars, reason: 'identity facts do not depend on the observer');
      expect(notifier.state.isLoading, isFalse);
    });

    test('a late answer from an earlier request cannot overwrite a newer retry', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      final Future<void> retry = notifier.loadObject();
      expect(catalog.callsFor('mars'), 2);
      catalog.answer('mars', 1, found(mars));
      await retry;
      expect(notifier.state.object, mars);
      // The first request answers last, with a failure.
      catalog.answer('mars', 0, offline);
      await settle();
      expect(notifier.state.object, mars);
      expect(notifier.state.error, isNull);
      expect(notifier.state.envelope?.availability, Availability.available);
      expect(notifier.state.isLoading, isFalse);
    });

    test('while a newer request is pending an older answer does not end loading', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      final Future<void> retry = notifier.loadObject();
      catalog.answer('mars', 0, offline);
      await settle();
      expect(notifier.state.isLoading, isTrue);
      expect(notifier.state.error, isNull);
      catalog.answer('mars', 1, found(mars));
      await retry;
      expect(notifier.state.object, mars);
    });

    test('an answer after dispose changes nothing and does not throw', () async {
      final ObjectDetailNotifier notifier = notifierFor('mars');
      notifier.dispose();
      catalog.answer('mars', 0, found(mars));
      await settle();
      expect(notifier.mounted, isFalse);
    });

    test('retrying one object never consumes another object\'s answer', () async {
      final ObjectDetailNotifier a = notifierFor('mars');
      final ObjectDetailNotifier b = notifierFor('venus');
      final Future<void> retryA = a.loadObject();
      catalog.answer('venus', 0, found(venus));
      await settle();
      expect(b.state.object, venus);
      expect(a.state.isLoading, isTrue);
      expect(a.state.object, isNull);
      catalog.answer('mars', 1, found(mars));
      await retryA;
      catalog.answer('mars', 0, offline);
      await settle();
      expect(a.state.object, mars);
      expect(b.state.object, venus);
    });
  });
}

class _ThrowingCatalog extends ScriptedCatalog {
  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async =>
      throw StateError('storage failed');
}
