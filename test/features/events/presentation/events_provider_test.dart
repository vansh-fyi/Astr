// What this tests: the events of one observing night as keyed, staleness-safe provider state (Phase 19 plan
// 15; D-01, D-02, D-05; T-19-23). The real providers, the real shared sky and the real Phase 18 scorer run;
// the event source, the qualified ephemeris, the weather and the clock are scripted and every payload is
// made up. Nothing opens a connection and no production service is contacted.
//
// The scripted night of a frame date is 18:00 to 06:00 UTC, dark from 20:00 to 04:00 UTC, in London
// (UTC+1 on 2026-10-11, so the frame of that date is 11:00 UTC to 11:00 UTC of the next day). Fixture
// behaviour only.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../catalog/presentation/providers/catalogue_visibility_provider_test.dart'
    show VisibilityRig, VisibilityTargets;
import '../../dashboard/presentation/providers/sky_verdict_provider_test.dart'
    show FixedVisibility, tProvenance;

DateTime _utc(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 10, day, hour, minute);

final DateTime frame11 = DateTime.utc(2026, 10, 11);
final DateTime frame12 = DateTime.utc(2026, 10, 12);
const GeoLocation madrid = GeoLocation(latitude: 40, longitude: -3);

/// A scripted source. It answers a span as the real source does for a list of events (an informational
/// event when its occurrence is in the half-open span, any other when its window overlaps), unless a
/// script says otherwise. It records every span asked.
class FakeEventSource implements ICelestialEventSource {
  FakeEventSource([Iterable<CelestialEvent> events = const <CelestialEvent>[]])
      : events = List<CelestialEvent>.of(events);

  final List<CelestialEvent> events;

  /// The events of the Nth call (zero based) instead of [events].
  final Map<int, List<CelestialEvent>> perCall = <int, List<CelestialEvent>>{};

  /// Replaces the answer for a span, when it returns non-null.
  EventSourceOutcome? Function(DateTime start, DateTime end, int attempt)? script;

  /// The Nth call waits for this before answering.
  final Map<int, Completer<void>> holds = <int, Completer<void>>{};

  final List<(DateTime, DateTime)> spans = <(DateTime, DateTime)>[];

  /// How often each span start was asked.
  final Map<DateTime, int> attempts = <DateTime, int>{};

  @override
  final EventCoverage coverage = EventCoverage(
      types: EventType.values.toSet(),
      startUtc: DateTime.utc(2000),
      endUtc: DateTime.utc(2100));

  @override
  Future<EventSourceOutcome> eventsBetween({
    required DateTime startUtc,
    required DateTime endUtc,
  }) async {
    final int call = spans.length;
    spans.add((startUtc, endUtc));
    final int attempt = attempts[startUtc] = (attempts[startUtc] ?? 0) + 1;
    final Completer<void>? held = holds[call];
    if (held != null) await held.future;
    final EventSourceOutcome? scripted = script?.call(startUtc, endUtc, attempt);
    if (scripted != null) return scripted;
    return EventsComputed(<CelestialEvent>[
      for (final CelestialEvent e in perCall[call] ?? events)
        if (e.kind == EventKind.informational
            ? !e.occurrenceUtc.isBefore(startUtc) && e.occurrenceUtc.isBefore(endUtc)
            : e.allowedStartUtc!.isBefore(endUtc) && e.allowedEndUtc!.isAfter(startUtc))
          e,
    ]);
  }
}

CelestialEvent informational(String id, DateTime at) => CelestialEvent.informational(
    id: id, type: EventType.equinox, name: id, occurrenceUtc: at);

/// A Mars and Jupiter conjunction whose window is 22:00 to 03:00 on the night of 2026-10-11.
CelestialEvent conjunction({
  String id = 'conjunction',
  DateTime? occurrence,
  DateTime? notBefore,
  DateTime? notAfter,
}) =>
    CelestialEvent.instantWindow(
      id: id,
      type: EventType.conjunction,
      name: 'Mars and Jupiter',
      occurrenceUtc: occurrence ?? _utc(11, 23),
      notBeforeUtc: notBefore ?? _utc(11, 22),
      notAfterUtc: notAfter ?? _utc(12, 3),
      targets: const <EventTarget>[
        BodyEventTarget(CelestialBody.mars),
        BodyEventTarget(CelestialBody.jupiter),
      ],
    );

/// A shower-like event with a window of several nights, to exercise the overlap rule.
CelestialEvent multiNight({String id = 'long-window'}) => CelestialEvent.multiNight(
      id: id,
      type: EventType.conjunction,
      name: 'Long window',
      occurrenceUtc: _utc(12, 3),
      startUtc: _utc(11, 20),
      endUtc: _utc(13, 2),
      targets: const <EventTarget>[
        BodyEventTarget(CelestialBody.mars),
        BodyEventTarget(CelestialBody.jupiter),
      ],
    );

/// The Astr Zone of whichever place is selected, so a place change finds its zone at once.
final Override zoneFollowsPlace = visibilityProvider.overrideWith((Ref ref) {
  final GeoLocation? place = ref.watch(
      astrContextProvider.select((AsyncValue<AstrContext> c) => c.valueOrNull?.location));
  return FixedVisibility(VisibilityState(
    lightPollution: LightPollution(
        visibilityIndex: 1,
        artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
        radiance: 0.05,
        mpsas: 21.9,
        source: LightPollutionSource.precise,
        zone: '1'),
    availability: Availability.available,
    location: place,
  ));
});

/// Both bodies are 50 degrees up from 21:00 to 04:00 UTC and -10 otherwise.
double up(DateTime t) => (t.hour >= 21 || t.hour < 4) ? 50 : -10;
double down(DateTime t) => -10;

class EventTargets extends VisibilityTargets {
  EventTargets({double Function(DateTime) profile = up}) {
    profiles[CelestialBody.mars] = profile;
    profiles[CelestialBody.jupiter] = profile;
  }

  final Map<CelestialBody, double Function(DateTime)> profiles =
      <CelestialBody, double Function(DateTime)>{};

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    final double Function(DateTime)? profile = profiles[body];
    if (profile == null) {
      return super.altitudeTrajectory(body: body, start: start, end: end, site: site);
    }
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(
          startUtc: start,
          endUtc: end,
          step: const Duration(minutes: 15),
          samples: <AstronomyAltitudeSample>[
            for (DateTime t = start; !t.isAfter(end); t = t.add(const Duration(minutes: 15)))
              (utc: t, altitudeDegrees: profile(t)),
          ],
        ),
        tProvenance);
  }
}

VisibilityRig rigFor(FakeEventSource source,
        {EventTargets? targets, List<Override> extra = const <Override>[]}) =>
    VisibilityRig(
      targets: targets ?? EventTargets(),
      extra: <Override>[
        celestialEventSourceProvider.overrideWithValue(source),
        ...extra,
      ],
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  CurrentInput<EventNight> read(VisibilityRig rig, DateTime frame) =>
      rig.container.read(eventsOfNightStateFamily(frame));

  Future<EventNight> settled(VisibilityRig rig, DateTime frame) async {
    read(rig, frame);
    await rig.settle();
    final CurrentInput<EventNight> state = read(rig, frame);
    expect(state.isLoading, isFalse, reason: 'the night has settled');
    return state.value!;
  }

  List<String> ids(EventNight night) =>
      <String>[for (final EvaluatedEvent r in night.rows) r.event.id];

  group('ownership', () {
    test('an event after midnight is listed under the night that began the evening before', () async {
      // 00:30 UTC on 2026-10-12 is 01:30 in London: the night of 2026-10-11.
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('after-midnight', _utc(12, 0, 30)),
      ]);
      final VisibilityRig rig = rigFor(source);

      final EventNight eleventh = await settled(rig, frame11);
      final EventNight twelfth = await settled(rig, frame12);

      expect(ids(eleventh), <String>['after-midnight']);
      expect(twelfth.rows, isEmpty);
      // The frame is local noon to local noon in London (UTC+1): 11:00 UTC to 11:00 UTC.
      expect(source.spans.first, (_utc(11, 11), _utc(12, 11)));
      expect(eleventh.rows.single.role, EventFrameRole.occurrence);
    });

    test('an event at 11:59:59 local belongs to the previous frame and one at 12:00:00 to this one', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('before-noon', DateTime.utc(2026, 10, 12, 10, 59, 59)),
        informational('at-noon', _utc(12, 11)),
      ]);
      final VisibilityRig rig = rigFor(source);

      expect(ids(await settled(rig, frame11)), <String>['before-noon']);
      expect(ids(await settled(rig, frame12)), <String>['at-noon']);
    });

    test('rows are in time order whatever order the source returned them in', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('late', _utc(12, 5)),
        informational('early', _utc(11, 15)),
        informational('middle', _utc(11, 22)),
      ]);
      final VisibilityRig rig = rigFor(source);

      expect(ids(await settled(rig, frame11)), <String>['early', 'middle', 'late']);
    });
  });

  group('the overlap rule', () {
    test('an overlap candidate that is rated is kept with role overlap', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[multiNight()]);
      final VisibilityRig rig = rigFor(source);

      final EventNight owner = await settled(rig, frame11);
      final EventNight overlap = await settled(rig, frame12);

      expect(owner.rows.single.role, EventFrameRole.occurrence);
      expect(overlap.rows.single.role, EventFrameRole.overlap);
      expect(overlap.rows.single.visibility.value!.status, EventVisibilityStatus.rated);
    });

    test('an overlap candidate that is Not visible is dropped', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[multiNight()]);
      // The occurrence frame still lists it (the window is up on the night of the 11th); the second
      // night has the targets below the horizon.
      final EventTargets targets = EventTargets(profile: (DateTime t) => t.isBefore(_utc(12, 12)) ? up(t) : -10);
      final VisibilityRig rig = rigFor(source, targets: targets);

      final EventNight owner = await settled(rig, frame11);
      final EventNight overlap = await settled(rig, frame12);

      expect(ids(owner), <String>['long-window']);
      expect(overlap.state, EventNightState.computed);
      expect(overlap.rows, isEmpty, reason: 'a Not visible secondary is dropped');
      expect(overlap.isEmptyPeriod, isTrue);
    });

    test('an occurrence row that is Not visible is still listed under its own night', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[conjunction()]);
      final VisibilityRig rig = rigFor(source, targets: EventTargets(profile: down));

      final EventNight night = await settled(rig, frame11);

      expect(night.rows.single.role, EventFrameRole.occurrence);
      expect(night.rows.single.visibility.value!.status, EventVisibilityStatus.notVisible);
    });
  });

  group('four distinct states', () {
    test('a valid empty period is computed with no rows and is not a failure', () async {
      final VisibilityRig rig = rigFor(FakeEventSource());

      final EventNight night = await settled(rig, frame11);

      expect(night.state, EventNightState.computed);
      expect(night.rows, isEmpty);
      expect(night.isEmptyPeriod, isTrue);
      expect(night.failure, isNull);
      expect(night.limit, isNull);
      expect(night.canRetry, isFalse);
      expect(night.noNight, isFalse);
    });

    test('a date outside coverage is dateUnsupported with its limit, never empty and never a Retry', () async {
      final FakeEventSource source = FakeEventSource()
        ..script = (_, __, ___) => const EventsDateUnsupported(AstronomyCoverageLimit.utcTai);
      final VisibilityRig rig = rigFor(source);

      final EventNight night = await settled(rig, frame11);
      retryEventsOfNightIn(rig.container, frame11);
      await rig.settle();

      expect(night.state, EventNightState.dateUnsupported);
      expect(night.limit, AstronomyCoverageLimit.utcTai);
      expect(night.isEmptyPeriod, isFalse);
      expect(night.canRetry, isFalse);
      expect(night.rows, isEmpty);
      expect(source.spans.length, 1, reason: 'Retry does not ask again for an unsupported date');
      expect(read(rig, frame11).availability, Availability.missingCoverage);
    });

    test('a recoverable source failure keeps its flag and Retry asks again', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('back', _utc(11, 22))])
        ..script = (_, __, int attempt) => attempt == 1
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: true)
            : null;
      final VisibilityRig rig = rigFor(source);

      final EventNight failed = await settled(rig, frame11);
      expect(failed.state, EventNightState.sourceFailure);
      expect(failed.recoverable, isTrue);
      expect(failed.canRetry, isTrue);
      expect(failed.failure!.message, 'Kernel unavailable');
      expect(failed.isEmptyPeriod, isFalse);
      expect(failed.rows, isEmpty);
      expect(read(rig, frame11).availability, Availability.unavailable);

      retryEventsOfNightIn(rig.container, frame11);
      await rig.settle();

      final EventNight again = read(rig, frame11).value!;
      expect(source.spans.length, 2);
      expect(again.state, EventNightState.computed);
      expect(ids(again), <String>['back']);
    });

    test('a non-recoverable source failure keeps its flag and Retry does nothing', () async {
      final FakeEventSource source = FakeEventSource()
        ..script = (_, __, ___) =>
            const EventsFailure(CalculationFailure('Kernel is corrupt'), recoverable: false);
      final VisibilityRig rig = rigFor(source);

      final EventNight failed = await settled(rig, frame11);
      retryEventsOfNightIn(rig.container, frame11);
      await rig.settle();

      expect(failed.state, EventNightState.sourceFailure);
      expect(failed.recoverable, isFalse);
      expect(failed.canRetry, isFalse);
      expect(source.spans.length, 1);
    });

    test('a source that throws is a non-recoverable failure, not an empty period', () async {
      final FakeEventSource source = FakeEventSource()
        ..script = (_, __, ___) => throw StateError('boom');
      final VisibilityRig rig = rigFor(source);

      final EventNight failed = await settled(rig, frame11);

      expect(failed.state, EventNightState.sourceFailure);
      expect(failed.recoverable, isFalse);
      expect(failed.isEmptyPeriod, isFalse);
    });

    test('a frame with no night keeps the informational row and gives the rateable row no verdict', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('equinox', _utc(11, 14)),
        conjunction(),
      ]);
      final EventTargets targets = EventTargets()
        ..night = AstronomyComputed<ObservingNight>(
            NoNight(
                civilDate: DateTime.utc(2026, 10, 11),
                frameStart: _utc(11, 11),
                frameEnd: _utc(12, 11)),
            tProvenance);
      final VisibilityRig rig = rigFor(source, targets: targets);

      final EventNight night = await settled(rig, frame11);

      expect(night.state, EventNightState.computed);
      expect(night.noNight, isTrue);
      expect(ids(night), <String>['equinox', 'conjunction']);
      expect(night.rows[0].visibility.value!.status, EventVisibilityStatus.informational);
      expect(night.rows[1].visibility.value!.status, EventVisibilityStatus.noNight);
      expect(night.rows[1].visibility.value!.visibility, isNull);
    });

    test('a night that could not be calculated leaves the rateable row with its own limit, not a failed list', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('equinox', _utc(11, 14)),
        conjunction(),
      ]);
      final EventTargets targets = EventTargets()
        ..night = const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation);
      final VisibilityRig rig = rigFor(source, targets: targets);

      final EventNight night = await settled(rig, frame11);

      expect(night.state, EventNightState.computed);
      expect(night.rows[0].visibility.value!.status, EventVisibilityStatus.informational);
      expect(night.rows[1].visibility.value!.status, EventVisibilityStatus.unavailable);
    });
  });

  group('staleness', () {
    test('a new place is pending in the same frame and shows none of the old place rows', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('old', _utc(11, 22))]);
      final VisibilityRig rig = rigFor(source, extra: <Override>[zoneFollowsPlace]);
      final EventNight london = await settled(rig, frame11);
      expect(ids(london), <String>['old']);
      expect(read(rig, frame11).key!.latitude, 51.5);
      source.events
        ..clear()
        ..add(informational('new', _utc(11, 21)));

      rig.move(_utc(11, 20, 30), place: madrid);
      final CurrentInput<EventNight> pending = read(rig, frame11);

      expect(pending.isLoading, isTrue);
      expect(pending.value, isNull);
      await rig.settle();
      final CurrentInput<EventNight> after = read(rig, frame11);
      expect(after.key!.latitude, madrid.latitude);
      expect(ids(after.value!), <String>['new']);
    });

    test('a new date is pending in the same frame and is keyed by its own date', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('eleventh', _utc(11, 22)),
        informational('twelfth', _utc(12, 22)),
      ]);
      final VisibilityRig rig = rigFor(source);
      await settled(rig, frame11);

      final CurrentInput<EventNight> first = read(rig, frame12);
      expect(first.isLoading, isTrue);
      expect(first.value, isNull);
      await rig.settle();

      final CurrentInput<EventNight> now = read(rig, frame12);
      expect(now.key!.instant, frame12);
      expect(ids(now.value!), <String>['twelfth']);
      expect(ids(read(rig, frame11).value!), <String>['eleventh'], reason: 'the first night is untouched');
    });

    test('a late source reply for a superseded place is dropped and never shown under the new one', () async {
      final FakeEventSource source = FakeEventSource()
        ..perCall[0] = <CelestialEvent>[informational('stale-london', _utc(11, 22))]
        ..perCall[1] = <CelestialEvent>[informational('fresh-madrid', _utc(11, 21))]
        ..holds[0] = Completer<void>();
      final VisibilityRig rig = rigFor(source, extra: <Override>[zoneFollowsPlace]);
      final List<CurrentInput<EventNight>> seen = <CurrentInput<EventNight>>[];
      rig.container.listen<CurrentInput<EventNight>>(eventsOfNightStateFamily(frame11),
          (CurrentInput<EventNight>? _, CurrentInput<EventNight> next) {
        if (next.value != null) seen.add(next);
      }, fireImmediately: true);
      await rig.settle();
      expect(source.spans.length, 1, reason: 'the first place is in flight, held');
      expect(seen, isEmpty);

      rig.move(_utc(11, 20, 30), place: madrid);
      await rig.settle();
      source.holds[0]!.complete();
      await rig.settle();

      expect(seen, isNotEmpty);
      expect(seen.every((CurrentInput<EventNight> r) => r.key!.latitude == madrid.latitude), isTrue,
          reason: 'nothing the old place computed is ever published');
      expect(seen.any((CurrentInput<EventNight> r) => ids(r.value!).contains('stale-london')), isFalse);
      final CurrentInput<EventNight> now = read(rig, frame11);
      expect(now.key!.latitude, madrid.latitude);
      expect(ids(now.value!), <String>['fresh-madrid']);
    });

    test('a minute tick keeps the settled rows and asks the source for nothing', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[conjunction()]);
      final VisibilityRig rig = rigFor(source);
      await settled(rig, frame11);

      await rig.tick(_utc(11, 20, 31));

      expect(source.spans.length, 1);
      expect(ids(read(rig, frame11).value!), <String>['conjunction']);
    });

    test('a rating is re-read at the new reference instant without asking the source again', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[conjunction()]);
      final VisibilityRig rig = VisibilityRig(
        targets: EventTargets(),
        selected: _utc(11, 20),
        isCurrentTime: false,
        extra: <Override>[celestialEventSourceProvider.overrideWithValue(source)],
      );
      final EventNight early = await settled(rig, frame11);
      expect(early.rows.single.visibility.value!.status, EventVisibilityStatus.rated);

      await rig.tick(_utc(12, 4), isCurrentTime: false);

      final EventNight late = read(rig, frame11).value!;
      expect(late.rows.single.visibility.value!.status, EventVisibilityStatus.ended);
      expect(source.spans.length, 1);
    });
  });

  group('the one source', () {
    test('the default source is the JPL source with its declared coverage', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      final ICelestialEventSource source = container.read(celestialEventSourceProvider);

      expect(source.coverage.supports(EventType.moonPhase), isTrue);
      expect(source.coverage.supports(EventType.opposition), isTrue);
      expect(source.coverage.supports(EventType.meteorShower), isFalse,
          reason: 'only the registered finders are declared');
    });
  });
}
