// What this tests: the keyed, bounded evaluation of an event on one observing night (Phase 19 plan 14;
// T-19-20). The real providers, the real shared sky and the real Phase 18 scorer run; only the qualified
// ephemeris, the weather and the clock are scripted, and every payload is made up. Nothing opens a
// connection and no production service is contacted.
//
// The scripted night of the selected frame is 18:00 to 06:00 UTC on 2026-10-11, dark from 20:00 to 04:00 UTC,
// in London (UTC+1 on that date). Fixture behaviour only.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../catalog/presentation/providers/catalogue_visibility_provider_test.dart'
    show VisibilityRig, VisibilityTargets, VisibilityWeather;
import '../../dashboard/presentation/providers/sky_verdict_provider_test.dart'
    show FixedVisibility, tProvenance;

DateTime _utc(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 10, day, hour, minute);

final DateTime _frame11 = DateTime.utc(2026, 10, 11);
final DateTime _frame12 = DateTime.utc(2026, 10, 12);
const GeoLocation _madrid = GeoLocation(latitude: 40, longitude: -3);

/// Both bodies are 50 degrees up from 21:00 to 04:00 local-night clock time (UTC) and -10 otherwise.
double _up(DateTime t) => (t.hour >= 21 || t.hour < 4) ? 50 : -10;
double _down(DateTime t) => -10;

/// The scripted boundary for the bodies an event looks at. Every curve, outcome and wait is its own.
class EventTargets extends VisibilityTargets {
  EventTargets();

  final Map<CelestialBody, double Function(DateTime)> profiles =
      <CelestialBody, double Function(DateTime)>{
    CelestialBody.mars: _up,
    CelestialBody.jupiter: _up,
  };
  final Map<CelestialBody, AstronomyOutcome<AstronomyTrajectory>> outcomes =
      <CelestialBody, AstronomyOutcome<AstronomyTrajectory>>{};

  /// When set, every body trajectory waits for it.
  Completer<void>? bodyHold;
  int calls = 0;
  final List<AstronomyObserverSite> bodySites = <AstronomyObserverSite>[];
  final List<(DateTime, DateTime)> intervals = <(DateTime, DateTime)>[];

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    if (body == CelestialBody.sun || body == CelestialBody.moon) {
      return super.altitudeTrajectory(
          body: body, start: start, end: end, site: site);
    }
    calls++;
    bodySites.add(site);
    intervals.add((start, end));
    final Completer<void>? waiting = bodyHold;
    if (waiting != null) await waiting.future;
    final AstronomyOutcome<AstronomyTrajectory>? scripted = outcomes[body];
    if (scripted != null) return scripted;
    final double Function(DateTime) altitude = profiles[body] ?? _down;
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(
          startUtc: start,
          endUtc: end,
          step: const Duration(minutes: 15),
          samples: <AstronomyAltitudeSample>[
            for (DateTime t = start;
                !t.isAfter(end);
                t = t.add(const Duration(minutes: 15)))
              (utc: t, altitudeDegrees: altitude(t)),
          ],
        ),
        tProvenance);
  }
}

/// The Astr Zone of whichever place is selected, so a place change finds its zone at once (the rig's own
/// visibility belongs to its first place only).
final Override _zoneFollowsPlace = visibilityProvider.overrideWith((Ref ref) {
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

CelestialEvent _event({
  String id = 'conjunction-mars-jupiter',
  DateTime? notBefore,
  DateTime? notAfter,
  DateTime? occurrence,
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

EventVisibilityRequest _ask(CelestialEvent event, [DateTime? frame]) =>
    (frameDate: frame ?? _frame11, event: event);

void main() {
  setUpAll(tz_data.initializeTimeZones);

  EventVisibility value(VisibilityRig rig, EventVisibilityRequest request) {
    final CurrentInput<EventVisibility> read =
        rig.container.read(eventVisibilityStateFamily(request));
    expect(read.isLoading, isFalse, reason: 'the evaluation has settled');
    return read.value!;
  }

  group('distinct outcomes', () {
    test('Too cloudy, Not visible and weather missing are three different results', () async {
      // Usable forecast cloud covers the whole clear opportunity.
      final EventTargets up = EventTargets();
      final VisibilityRig cloudy = VisibilityRig(
          targets: up, weather: VisibilityWeather()..cloud = 100);
      cloudy.container.read(eventVisibilityStateFamily(_ask(_event())));
      await cloudy.settle();
      final EventVisibility tooCloudy = value(cloudy, _ask(_event()));

      // No clear opportunity at all: the targets are never up.
      final EventTargets down = EventTargets()
        ..profiles[CelestialBody.mars] = _down
        ..profiles[CelestialBody.jupiter] = _down;
      final VisibilityRig dark = VisibilityRig(targets: down);
      dark.container.read(eventVisibilityStateFamily(_ask(_event())));
      await dark.settle();
      final EventVisibility notVisible = value(dark, _ask(_event()));

      // The forecast holds no hour of the night: the clear-sky tier and the clouds not included.
      final VisibilityRig missing = VisibilityRig(
          targets: EventTargets(), weather: VisibilityWeather()..hours = 0);
      missing.container.read(eventVisibilityStateFamily(_ask(_event())));
      await missing.settle();
      final EventVisibility noWeather = value(missing, _ask(_event()));

      expect(tooCloudy.status, EventVisibilityStatus.tooCloudy);
      expect(notVisible.status, EventVisibilityStatus.notVisible);
      expect(noWeather.status, EventVisibilityStatus.rated);
      expect(noWeather.visibility!.cloudIncluded, isFalse);
      expect(noWeather.visibility!.tier, isNotNull);
      expect(tooCloudy.visibility!.cloudIncluded, isTrue);
    });

    test('forecast cloud that is clear gives a rated event with the cloud included', () async {
      final VisibilityRig rig = VisibilityRig(targets: EventTargets());
      rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await rig.settle();

      final EventVisibility result = value(rig, _ask(_event()));

      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.cloudIncluded, isTrue);
      expect(result.visibility!.window, isNotNull);
    });

    test('an unsupported date and an ephemeris failure are unavailable with their own limits', () async {
      final EventTargets unsupported = EventTargets()
        ..outcomes[CelestialBody.mars] = const AstronomyDateUnsupported<AstronomyTrajectory>(
            AstronomyCoverageLimit.kernel);
      final VisibilityRig dateRig = VisibilityRig(targets: unsupported);
      dateRig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await dateRig.settle();
      final EventVisibility date = value(dateRig, _ask(_event()));

      final EventTargets failing = EventTargets()
        ..outcomes[CelestialBody.mars] = const AstronomyFailure<AstronomyTrajectory>(
            AstronomyFailureKind.calculation,
            recoverable: true);
      final VisibilityRig failRig = VisibilityRig(targets: failing);
      failRig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await failRig.settle();
      final EventVisibility failure = value(failRig, _ask(_event()));

      expect(date.status, EventVisibilityStatus.unavailable);
      expect(date.cause, CatalogueVisibilityCause.unsupportedPosition);
      expect(date.science!.limit, CataloguePositionLimit.dateNotSupported);
      expect(failure.status, EventVisibilityStatus.unavailable);
      expect(failure.cause, CatalogueVisibilityCause.calculationFailed);
      expect(failure.science!.limit, CataloguePositionLimit.unavailable);
      // A failed calculation is asked again, never remembered.
      expect(failRig.container.read(eventVisibilityGateProvider).cached, 0);
      expect(dateRig.container.read(eventVisibilityGateProvider).cached, 1);
    });

    test('an informational event asks for no trajectory and keeps its time', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(targets: targets);
      final CelestialEvent equinox = CelestialEvent.informational(
          id: 'equinox', type: EventType.equinox, name: 'Equinox', occurrenceUtc: _utc(11, 20));
      rig.container.read(eventVisibilityStateFamily(_ask(equinox)));
      await rig.settle();

      final EventVisibility result = value(rig, _ask(equinox));

      expect(result.status, EventVisibilityStatus.informational);
      expect(targets.calls, 0);
    });

    test('an event whose window never meets the night has no opportunity and asks for nothing', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(targets: targets);
      final CelestialEvent day = _event(
          id: 'daylight', occurrence: _utc(11, 14), notBefore: _utc(11, 12), notAfter: _utc(11, 16));
      rig.container.read(eventVisibilityStateFamily(_ask(day)));
      await rig.settle();

      final EventVisibility result = value(rig, _ask(day));

      expect(result.status, EventVisibilityStatus.notVisible);
      expect(targets.calls, 0);
    });

    test('the trajectory is asked for exactly the clipped interval', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(targets: targets);
      rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await rig.settle();

      // The window is 22:00 to 03:00 and the night 18:00 to 06:00: the clip is the window.
      expect(targets.intervals, everyElement((_utc(11, 22), _utc(12, 3))));
      expect(targets.calls, 2);
    });
  });

  group('the reference instant', () {
    test('the selected night is rated from the selected instant, another night from its start', () async {
      // 01:00 UTC on 2026-10-12 is 02:00 local: still the night of 2026-10-11.
      final VisibilityRig rig = VisibilityRig(
          targets: EventTargets(), selected: _utc(12, 1), isCurrentTime: false);
      rig.container.listen(selectedNightFrameProvider, (_, __) {});
      await rig.settle();
      expect(rig.container.read(selectedNightFrameProvider), _frame11);
      final CelestialEvent tonight = _event();
      final CelestialEvent tomorrow = _event(
          id: 'tomorrow',
          occurrence: _utc(12, 23),
          notBefore: _utc(12, 22),
          notAfter: _utc(13, 3));
      rig.container.read(eventVisibilityStateFamily(_ask(tonight)));
      rig.container.read(eventVisibilityStateFamily(_ask(tomorrow, _frame12)));
      await rig.settle();

      final EventVisibility selected = value(rig, _ask(tonight));
      final EventVisibility other = value(rig, _ask(tomorrow, _frame12));

      expect(selected.reference, _utc(12, 1));
      expect(selected.visibility!.usableDuration, const Duration(hours: 2));
      expect(other.reference, _utc(12, 18));
      expect(other.visibility!.usableDuration, const Duration(hours: 5));
    });

    test('moving the selected instant re-projects a settled rating and asks for nothing', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(
          targets: targets, selected: _utc(11, 20), isCurrentTime: false);
      rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await rig.settle();
      final EventVisibility early = value(rig, _ask(_event()));
      final int asked = targets.calls;

      await rig.tick(_utc(12, 4), isCurrentTime: false);
      final EventVisibility late = value(rig, _ask(_event()));

      expect(early.status, EventVisibilityStatus.rated);
      expect(early.visibility!.usableDuration, const Duration(hours: 5));
      expect(late.status, EventVisibilityStatus.ended);
      expect(targets.calls, asked);
    });

    test('the same event for the selected night reads the same through either entry', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(targets: targets);
      rig.container.listen(selectedNightFrameProvider, (_, __) {});
      await rig.settle();
      final DateTime selectedFrame = rig.container.read(selectedNightFrameProvider)!;
      final CelestialEvent event = _event();
      // One reader builds its ask from the selected frame, the other names the frame date.
      final EventVisibilityRequest viaHome = (frameDate: selectedFrame, event: event);
      final EventVisibilityRequest viaForecast = (frameDate: _frame11, event: _event());
      rig.container.read(eventVisibilityStateFamily(viaHome));
      rig.container.read(eventVisibilityStateFamily(viaForecast));
      await rig.settle();

      expect(value(rig, viaHome), value(rig, viaForecast));
      expect(rig.container.read(eventVisibilityGateProvider).started, 1);
      expect(targets.calls, 2);
    });
  });

  group('keyed and bounded', () {
    test('a new place is pending in the same frame and shows no rating of the old one', () async {
      final EventTargets targets = EventTargets();
      final VisibilityRig rig = VisibilityRig(
          targets: targets, extra: <Override>[_zoneFollowsPlace]);
      rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await rig.settle();
      final CurrentInput<EventVisibility> before =
          rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      expect(before.value!.status, EventVisibilityStatus.rated);

      rig.move(_utc(11, 20, 30), place: _madrid);
      final CurrentInput<EventVisibility> pending =
          rig.container.read(eventVisibilityStateFamily(_ask(_event())));

      expect(pending.isLoading, isTrue);
      expect(pending.value, isNull);
      await rig.settle();
      final CurrentInput<EventVisibility> after =
          rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      expect(after.key!.latitude, _madrid.latitude);
      expect(after.value, isNotNull);
      expect(targets.bodySites.last.latitudeDegrees, _madrid.latitude);
    });

    test('a new date is pending in the same frame and its own result is rated from its own start', () async {
      final VisibilityRig rig = VisibilityRig(targets: EventTargets());
      rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      await rig.settle();
      final CelestialEvent tomorrow = _event(
          id: 'tomorrow',
          occurrence: _utc(12, 23),
          notBefore: _utc(12, 22),
          notAfter: _utc(13, 3));

      final CurrentInput<EventVisibility> first =
          rig.container.read(eventVisibilityStateFamily(_ask(tomorrow, _frame12)));
      expect(first.isLoading, isTrue);
      expect(first.value, isNull);
      await rig.settle();

      final CurrentInput<EventVisibility> settled =
          rig.container.read(eventVisibilityStateFamily(_ask(tomorrow, _frame12)));
      expect(settled.key!.instant, _frame12);
      expect(settled.key!.identity, endsWith('|tomorrow'));
      expect(settled.value!.status, EventVisibilityStatus.rated);
    });

    test('a late reply for a superseded place is dropped, never shown under the new one', () async {
      final EventTargets targets = EventTargets()..bodyHold = Completer<void>();
      final VisibilityRig rig = VisibilityRig(
          targets: targets, extra: <Override>[_zoneFollowsPlace]);
      final List<CurrentInput<EventVisibility>> seen = <CurrentInput<EventVisibility>>[];
      rig.container.listen<CurrentInput<EventVisibility>>(
          eventVisibilityStateFamily(_ask(_event())),
          (CurrentInput<EventVisibility>? _, CurrentInput<EventVisibility> next) {
        if (next.value != null) seen.add(next);
      }, fireImmediately: true);
      await rig.settle();
      expect(targets.calls, 1, reason: 'the first place is in flight, held');
      expect(seen, isEmpty);

      rig.move(_utc(11, 20, 30), place: _madrid);
      await rig.settle();
      targets.bodyHold!.complete();
      await rig.settle();

      expect(seen, isNotEmpty);
      expect(seen.every((CurrentInput<EventVisibility> r) => r.key!.latitude == _madrid.latitude), isTrue,
          reason: 'nothing the old place computed is ever published');
      final CurrentInput<EventVisibility> now =
          rig.container.read(eventVisibilityStateFamily(_ask(_event())));
      expect(now.key!.latitude, _madrid.latitude);
      expect(now.value!.status, EventVisibilityStatus.rated);
    });

    test('at most four evaluations run at once', () async {
      final EventTargets targets = EventTargets()..bodyHold = Completer<void>();
      final VisibilityRig rig = VisibilityRig(targets: targets);
      final List<CelestialEvent> events = <CelestialEvent>[
        for (int i = 0; i < 8; i++) _event(id: 'event-$i'),
      ];
      for (final CelestialEvent e in events) {
        rig.container.read(eventVisibilityStateFamily(_ask(e)));
      }
      await rig.settle();
      final EventVisibilityGate gate = rig.container.read(eventVisibilityGateProvider);

      expect(gate.active, 4);
      expect(gate.queued, 4);

      targets.bodyHold!.complete();
      await rig.settle();

      expect(gate.started, 8);
      expect(gate.peakActive, 4);
      expect(gate.active, 0);
      for (final CelestialEvent e in events) {
        expect(value(rig, _ask(e)).status, EventVisibilityStatus.rated, reason: e.id);
      }
    });

    test('the oldest settled result is dropped first', () async {
      final EventVisibilityGate gate = EventVisibilityGate(capacity: 2);
      EventVisibility result() =>
          EventVisibility.informational(reference: _utc(11, 20));
      for (final String key in <String>['a', 'b']) {
        await gate.run(key, compute: () async => result(), wanted: () => true);
      }
      // Reading 'a' makes 'b' the oldest.
      await gate.run('a', compute: () async => result(), wanted: () => true);
      await gate.run('c', compute: () async => result(), wanted: () => true);

      expect(gate.holds('a'), isTrue);
      expect(gate.holds('b'), isFalse);
      expect(gate.holds('c'), isTrue);
      expect(gate.cached, 2);
    });

    test('work nobody still wants is not started', () async {
      final EventVisibilityGate gate = EventVisibilityGate(maxActive: 1);
      final Completer<void> release = Completer<void>();
      bool ranSecond = false;
      final Future<EventVisibility?> first = gate.run('first',
          compute: () async {
            await release.future;
            return EventVisibility.informational(reference: _utc(11, 20));
          },
          wanted: () => true);
      bool wanted = true;
      final Future<EventVisibility?> second = gate.run('second',
          compute: () async {
            ranSecond = true;
            return EventVisibility.informational(reference: _utc(11, 20));
          },
          wanted: () => wanted);
      wanted = false;
      release.complete();

      expect(await first, isNotNull);
      expect(await second, isNull);
      expect(ranSecond, isFalse);
    });
  });

  group('weather over the event window', () {
    final DataEnvelope<WeatherForecast> forecast = VisibilityWeather().envelope();
    final (DateTime, DateTime) supported = (_utc(9, 0), _utc(14, 0));

    test('a covered hour carries its cloud; an uncovered hour is null, never clear', () {
      final List<EventCloudHour> hours = eventCloudHoursFor(
        weather: forecast,
        start: _utc(11, 12),
        end: _utc(11, 20),
        now: _utc(11, 12),
        supported: supported,
      );

      // The forecast starts at 17:00 UTC: 12:00 to 16:00 are not covered.
      expect(hours.map((EventCloudHour h) => h.start.hour), <int>[12, 13, 14, 15, 16, 17, 18, 19]);
      expect(hours.take(5).every((EventCloudHour h) => h.cloudFraction == null), isTrue);
      expect(hours.skip(5).map((EventCloudHour h) => h.cloudFraction), everyElement(0.05));
    });

    test('no forecast at all leaves every hour uncovered', () {
      final List<EventCloudHour> hours = eventCloudHoursFor(
        weather: null,
        start: _utc(11, 22),
        end: _utc(12, 1),
        now: _utc(11, 12),
        supported: supported,
      );
      expect(hours.length, 3);
      expect(hours.every((EventCloudHour h) => h.cloudFraction == null), isTrue);
    });

    test('hours outside the supported window are uncovered even when the payload holds them', () {
      final List<EventCloudHour> hours = eventCloudHoursFor(
        weather: forecast,
        start: _utc(11, 20),
        end: _utc(11, 22),
        now: _utc(11, 12),
        supported: (_utc(20, 0), _utc(21, 0)),
      );
      expect(hours.every((EventCloudHour h) => h.cloudFraction == null), isTrue);
    });

    test('an empty window has no hours', () {
      expect(
        eventCloudHoursFor(
            weather: forecast, start: _utc(11, 22), end: _utc(11, 22), now: _utc(11, 12), supported: supported),
        isEmpty,
      );
    });
  });
}
