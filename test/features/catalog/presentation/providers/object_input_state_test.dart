// An object's rise, set, transit and visibility graph depend on the observer
// (place, date and night), unlike its identity facts. They are keyed by the
// object plus exactly those inputs: a new place or date is pending in the
// first frame and no earlier result appears under it, a late reply for a
// superseded key is rejected, a failed or null computation is never a
// confident "never rises", and a recovered retry clears the error.
import 'dart:async';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/providers/tonight_highlights_provider_test.dart'
    show Observer, dehradun, delhi;

/// A scripted sky. Events fall at 06:00, 12:00 and 18:00 UTC on the date asked
/// for, with the place's latitude in the minute, so another place or date reads
/// differently. The night runs 18:00 to 06:00 UTC. A latitude in [hold] waits
/// for [release]; [fail] throws; [nullEvents] returns the legacy nulls.
class ObjectSky extends Fake implements IObservingEphemeris {
  ObjectSky({this.fail = false, this.nullEvents = false, this.noNight = false});

  bool fail;
  bool nullEvents;
  bool noNight;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  int eventCalls = 0;
  int trajectoryCalls = 0;

  void release(double latitude) => hold.remove(latitude)!.complete();

  Future<void> _gate(double lat) async {
    final Completer<void>? gate = hold[lat];
    if (gate != null) await gate.future;
    if (fail) throw StateError('ephemeris unavailable');
  }

  @override
  Future<Map<String, DateTime?>> calculateRiseSetTransit({
    required CelestialBody body,
    String? starName,
    required DateTime date,
    required double lat,
    required double long,
  }) async {
    eventCalls++;
    await _gate(lat);
    if (nullEvents) return <String, DateTime?>{'rise': null, 'set': null, 'transit': null};
    final DateTime d = date.toUtc();
    final int minute = lat.round() % 60;
    return <String, DateTime?>{
      'rise': DateTime.utc(d.year, d.month, d.day, 6, minute),
      'transit': DateTime.utc(d.year, d.month, d.day, 12, minute),
      'set': DateTime.utc(d.year, d.month, d.day, 18, minute),
    };
  }

  @override
  Future<ObservingNight> getObservingNight({required DateTime instant, required double lat, required double long}) async {
    await _gate(lat);
    final DateTime d = instant.toUtc();
    if (noNight) {
      return NoNight(
          civilDate: DateTime(d.year, d.month, d.day),
          frameStart: DateTime.utc(d.year, d.month, d.day, 6),
          frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 6));
    }
    final DateTime start = DateTime.utc(d.year, d.month, d.day, 18);
    return NightInterval(
        civilDate: DateTime(d.year, d.month, d.day),
        frameStart: DateTime.utc(d.year, d.month, d.day, 6),
        frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 6),
        start: start,
        end: start.add(const Duration(hours: 12)),
        hasSunset: true,
        hasSunrise: true);
  }

  List<GraphPoint> _curve(DateTime start, Duration duration, double Function(int minutes) value) => <GraphPoint>[
        for (int m = 0; m <= duration.inMinutes; m += 15) GraphPoint(time: start.add(Duration(minutes: m)), value: value(m)),
      ];

  /// A body's altitude: the place's latitude halved, so each place's graph is
  /// recognisable.
  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    trajectoryCalls++;
    await _gate(lat);
    return _curve(startTime, duration, (int m) => lat / 2 + m / 60);
  }

  @override
  Future<List<GraphPoint>> calculateMoonTrajectory({
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    await _gate(lat);
    return _curve(startTime, duration, (int m) => 5);
  }

  /// A fixed object's altitude: a sine over 24 hours, rising 08:06 and setting
  /// 20:06 UTC when the scan starts at 06:00.
  @override
  Future<List<GraphPoint>> calculateFixedObjectTrajectory({
    required double ra,
    required double dec,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    trajectoryCalls++;
    await _gate(lat);
    return _curve(startTime, duration, (int m) => 40 * math.sin(2 * math.pi * (m / 60 - 2.1) / 24));
  }
}

class _ObjectsSource implements CatalogObjectSource {
  _ObjectsSource(this.objects);
  final List<CelestialObject> objects;
  @override
  String get provider => 'test';
  @override
  int get schemaVersion => 1;
  @override
  bool get isComplete => false;
  @override
  Future<CelestialObject?> find(String id) async {
    for (final CelestialObject o in objects) {
      if (o.id == id) return o;
    }
    return null;
  }
}

/// An observer whose selection is not resolved until [resolve].
class SlowObserver extends Observer {
  final Completer<void> gate = Completer<void>();
  @override
  Future<AstrContext> build() async {
    await gate.future;
    return super.build();
  }
}

const CelestialObject mars = CelestialObject(
    id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: '', magnitude: -2.9, ephemerisId: 4);
const CelestialObject sirius = CelestialObject(
    id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46, ra: 101.287, dec: -16.716);
const CelestialObject nameless = CelestialObject(id: 'blank', name: 'Blank', type: CelestialType.star, iconPath: '');

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late Observer observer;
  late ObjectSky sky;

  ProviderContainer containerFor({ObjectSky? script, Observer? who, List<CelestialObject>? objects}) {
    observer = who ?? Observer();
    sky = script ?? ObjectSky();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => observer),
      observingEphemerisProvider.overrideWithValue(sky),
      if (objects != null) catalogRepositoryProvider.overrideWithValue(CatalogRepositoryImpl(source: _ObjectsSource(objects))),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> settle() async {
    for (int i = 0; i < 25; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  CurrentInput<ObjectEvents> eventsOf(ProviderContainer c, CelestialObject o) => c.read(objectEventsStateProvider(o));
  CurrentInput<VisibilityGraphData> graphOf(ProviderContainer c, String id) => c.read(visibilityGraphStateProvider(id));

  void keepAlive(ProviderContainer c, CelestialObject o) {
    c.listen<CurrentInput<ObjectEvents>>(objectEventsStateProvider(o), (_, __) {});
    c.listen<CurrentInput<VisibilityGraphData>>(visibilityGraphStateProvider(o.id), (_, __) {});
  }

  group('rise, set and transit', () {
    test('a body\'s events are keyed to the object, the place and the local date', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final CurrentInput<ObjectEvents> events = eventsOf(c, mars);
      expect(events.hasValue, isTrue);
      expect(events.value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
      expect(events.value!.transit, DateTime.utc(2026, 10, 12, 12, 30));
      expect(events.value!.set, DateTime.utc(2026, 10, 12, 18, 30));
      expect(events.availability, Availability.available);
      final ObserverInputKey key = c.read(objectEventsInputKeyProvider(mars))!;
      expect(key.identity, 'mars');
      expect(key, isNot(c.read(objectEventsInputKeyProvider(sirius))));
    });

    test('a pending selection is pending, not an all-null result', () async {
      final SlowObserver slow = SlowObserver();
      final ProviderContainer c = containerFor(who: slow);
      keepAlive(c, mars);
      await settle();
      final CurrentInput<ObjectEvents> waiting = eventsOf(c, mars);
      expect(waiting.isLoading, isTrue);
      expect(waiting.hasValue, isFalse);
      expect(waiting.hasError, isFalse);
      expect(sky.eventCalls, 0, reason: 'nothing is calculated before the place is known');
      slow.gate.complete();
      await settle();
      expect(eventsOf(c, mars).hasValue, isTrue);
    });

    test('a new place is pending in the first frame, never the old place\'s events, and a late reply is rejected', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()..hold[dehradun.latitude] = Completer<void>());
      keepAlive(c, mars);
      await settle();
      expect(eventsOf(c, mars).isLoading, isTrue, reason: 'the first place is still calculating');
      observer.select(place: delhi);
      // Same frame as the change: no value from anywhere.
      expect(eventsOf(c, mars).isLoading, isTrue);
      expect(eventsOf(c, mars).hasValue, isFalse);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 12, 6, 29));
      sky.release(dehradun.latitude);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 12, 6, 29), reason: 'the late reply for the first place is dropped');
    });

    test('a settled place A is replaced by pending B in the first frame, then B\'s events', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
      sky.hold[delhi.latitude] = Completer<void>();
      observer.select(place: delhi);
      final CurrentInput<ObjectEvents> first = eventsOf(c, mars);
      expect(first.isLoading, isTrue);
      expect(first.hasValue, isFalse, reason: 'A\'s events never appear under B');
      sky.release(delhi.latitude);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 12, 6, 29));
    });

    test('a new date is pending at once; a minute of the same day refreshes quietly', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final int calls = sky.eventCalls;
      observer.select(date: DateTime.utc(2026, 10, 12, 9, 1));
      final CurrentInput<ObjectEvents> sameDay = eventsOf(c, mars);
      expect(sameDay.hasValue, isTrue, reason: 'the same key keeps its value quietly');
      expect(sameDay.isLoading, isFalse);
      await settle();
      expect(sky.eventCalls, calls, reason: 'a minute tick recalculates nothing');
      observer.select(date: DateTime.utc(2026, 10, 13, 9));
      expect(eventsOf(c, mars).isLoading, isTrue);
      expect(eventsOf(c, mars).hasValue, isFalse);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 13, 6, 30));
    });

    test('a fixed object\'s events come from its trajectory and follow the same key', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, sirius);
      await settle();
      final ObjectEvents events = eventsOf(c, sirius).value!;
      expect(events.rise!.isAfter(DateTime.utc(2026, 10, 12, 7, 59)) && events.rise!.isBefore(DateTime.utc(2026, 10, 12, 8, 16)), isTrue,
          reason: '${events.rise}');
      expect(events.set!.isAfter(DateTime.utc(2026, 10, 12, 19, 59)) && events.set!.isBefore(DateTime.utc(2026, 10, 12, 20, 16)), isTrue,
          reason: '${events.set}');
      observer.select(place: delhi);
      expect(eventsOf(c, sirius).hasValue, isFalse);
    });

    test('a failed calculation is a failure, never "never rises"', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(fail: true));
      keepAlive(c, mars);
      keepAlive(c, sirius);
      await settle();
      for (final CelestialObject o in <CelestialObject>[mars, sirius]) {
        final CurrentInput<ObjectEvents> events = eventsOf(c, o);
        expect(events.hasError, isTrue, reason: o.id);
        expect(events.hasValue, isFalse, reason: o.id);
        expect(events.availability, Availability.unavailable);
        expect(canRetryCalculation(events.error), isTrue);
      }
    });

    test('legacy null events are a value with unknown times, never an error or an absence claim', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(nullEvents: true));
      keepAlive(c, mars);
      await settle();
      final CurrentInput<ObjectEvents> events = eventsOf(c, mars);
      expect(events.hasError, isFalse);
      expect(events.hasValue, isTrue);
      expect(events.value!.rise, isNull);
      expect(events.value!.set, isNull);
      expect(events.value!.transit, isNull);
      expect(events.value!.hasAnyTime, isFalse);
    });

    test('a recovered retry clears the error and a failing retry keeps the reason quietly', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(fail: true));
      keepAlive(c, mars);
      await settle();
      expect(eventsOf(c, mars).hasError, isTrue);
      sky.fail = false;
      c.invalidate(objectEventsResultProvider(mars));
      // While it runs, the limitation stays for the same key: no flicker.
      expect(eventsOf(c, mars).hasError, isTrue);
      await settle();
      final CurrentInput<ObjectEvents> recovered = eventsOf(c, mars);
      expect(recovered.hasError, isFalse);
      expect(recovered.error, isNull);
      expect(recovered.value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
    });

    test('an object with no sky position is unsupported, not support and not retryable', () async {
      final ProviderContainer c = containerFor(objects: <CelestialObject>[nameless]);
      keepAlive(c, nameless);
      await settle();
      final CurrentInput<ObjectEvents> events = eventsOf(c, nameless);
      expect(events.hasError, isTrue);
      expect(events.error, isA<ObjectInputUnsupported>());
      expect(events.availability, Availability.missingCoverage);
      expect(canRetryCalculation(events.error), isFalse);
      expect(sky.eventCalls, 0);
    });
  });

  group('the place\'s UTC offset label', () {
    test('is withheld while the selection is unresolved, never the phone\'s offset', () async {
      final SlowObserver slow = SlowObserver();
      final ProviderContainer c = containerFor(who: slow);
      c.listen<String?>(locationOffsetLabelProvider, (_, __) {});
      await settle();
      expect(c.read(locationOffsetLabelProvider), isNull);
      slow.gate.complete();
      await settle();
      expect(c.read(locationOffsetLabelProvider), 'UTC+5:30');
    });

    test('follows the place and the date, including daylight saving', () async {
      final ProviderContainer c = containerFor();
      c.listen<String?>(locationOffsetLabelProvider, (_, __) {});
      await settle();
      expect(c.read(locationOffsetLabelProvider), 'UTC+5:30');
      observer.select(place: const GeoLocation(latitude: 51.5, longitude: -0.1));
      expect(c.read(locationOffsetLabelProvider), 'UTC+1', reason: 'London in October 2026 is on summer time');
      observer.select(date: DateTime.utc(2026, 12, 12, 9));
      expect(c.read(locationOffsetLabelProvider), 'UTC+0');
      observer.select(place: const GeoLocation(latitude: 40.7, longitude: -74));
      expect(c.read(locationOffsetLabelProvider), 'UTC-5');
    });

    test('formats half-hour and negative offsets', () {
      expect(formatUtcOffset(const Duration(hours: 5, minutes: 30)), 'UTC+5:30');
      expect(formatUtcOffset(const Duration(hours: -5)), 'UTC-5');
      expect(formatUtcOffset(const Duration(hours: -3, minutes: -30)), 'UTC-3:30');
      expect(formatUtcOffset(Duration.zero), 'UTC+0');
    });
  });

  group('visibility graph', () {
    test('the graph is keyed to the object, the place and the night', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'mars');
      expect(graph.hasValue, isTrue);
      expect(graph.value!.objectCurve.first.value, closeTo(dehradun.latitude / 2, 1e-9));
      final ObserverInputKey key = c.read(visibilityGraphInputKeyProvider('mars'))!;
      expect(key.identity, 'mars');
      expect(key, isNot(c.read(visibilityGraphInputKeyProvider('sirius'))));
    });

    test('a new place replaces the points in the first frame and a late reply for the old place is rejected', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()..hold[dehradun.latitude] = Completer<void>());
      keepAlive(c, mars);
      await settle();
      expect(graphOf(c, 'mars').isLoading, isTrue);
      observer.select(place: delhi);
      expect(graphOf(c, 'mars').isLoading, isTrue);
      expect(graphOf(c, 'mars').hasValue, isFalse);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve.first.value, closeTo(delhi.latitude / 2, 1e-9));
      sky.release(dehradun.latitude);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve.first.value, closeTo(delhi.latitude / 2, 1e-9),
          reason: 'the late graph for the first place is dropped');
    });

    test('settled A gives way to pending B in the first frame, then B\'s points', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve.first.value, closeTo(dehradun.latitude / 2, 1e-9));
      sky.hold[delhi.latitude] = Completer<void>();
      observer.select(place: delhi);
      expect(graphOf(c, 'mars').hasValue, isFalse, reason: 'A\'s points never appear under B');
      sky.release(delhi.latitude);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve.first.value, closeTo(delhi.latitude / 2, 1e-9));
    });

    test('a new date is pending at once; a minute of the same night recalculates nothing', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final int calls = sky.trajectoryCalls;
      observer.select(date: DateTime.utc(2026, 10, 12, 9, 1));
      expect(graphOf(c, 'mars').hasValue, isTrue);
      await settle();
      expect(sky.trajectoryCalls, calls);
      observer.select(date: DateTime.utc(2026, 10, 14, 9));
      expect(graphOf(c, 'mars').hasValue, isFalse);
      expect(graphOf(c, 'mars').isLoading, isTrue);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve.first.time, DateTime.utc(2026, 10, 14, 18));
    });

    test('a fixed object plots its own trajectory', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, sirius);
      await settle();
      expect(graphOf(c, 'sirius').hasValue, isTrue);
      expect(graphOf(c, 'sirius').value!.objectCurve, isNotEmpty);
    });

    test('a night that does not exist is a confirmed no-night result, not a failure', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(noNight: true));
      keepAlive(c, mars);
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'mars');
      expect(graph.error, isA<NoObservingNight>());
      expect(graph.availability, Availability.confirmedAbsence);
      expect(canRetryCalculation(graph.error), isFalse);
    });

    test('a thrown failure is unavailable and retryable; a recovered retry clears it', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(fail: true));
      keepAlive(c, mars);
      await settle();
      final CurrentInput<VisibilityGraphData> failed = graphOf(c, 'mars');
      expect(failed.hasError, isTrue);
      expect(failed.availability, Availability.unavailable);
      expect(canRetryCalculation(failed.error), isTrue);
      sky.fail = false;
      c.invalidate(visibilityGraphResultProvider('mars'));
      await settle();
      final CurrentInput<VisibilityGraphData> recovered = graphOf(c, 'mars');
      expect(recovered.hasError, isFalse);
      expect(recovered.hasValue, isTrue);
    });

    test('an object with no sky position is unsupported and the service is never asked', () async {
      final ProviderContainer c = containerFor(objects: <CelestialObject>[nameless]);
      keepAlive(c, nameless);
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'blank');
      expect(graph.error, isA<ObjectInputUnsupported>());
      expect(canRetryCalculation(graph.error), isFalse);
      expect(sky.trajectoryCalls, 0);
    });

    test('an object the catalogue does not list is missing, with no calculation', () async {
      final ProviderContainer c = containerFor(objects: <CelestialObject>[]);
      c.listen<CurrentInput<VisibilityGraphData>>(visibilityGraphStateProvider('ghost'), (_, __) {});
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'ghost');
      expect(graph.error, isA<ObjectInputMissing>());
      expect(sky.trajectoryCalls, 0);
    });
  });
}
