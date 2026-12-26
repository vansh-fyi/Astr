// An object's rise, set and visibility graph depend on the observer (place,
// zone, effective height, date and night), unlike its identity facts. They
// are keyed by the object plus exactly those inputs: a new place or date is
// pending in the first frame and no earlier result appears under it, a late
// reply for a superseded key is rejected, and a recovered retry clears the
// error. Since Phase 11 (11-05) the events are the qualified typed day: a
// planet's from dailyEvents, a stored sky direction's from fixedDailyEvents
// at the standard altitude, never interpolated from a curve. A certified
// crossing, a confirmed absence, an indeterminate slot, an unsupported date,
// a height requirement and a failure stay distinct, and an object with no sky
// position is unsupported input, not a calculation outcome.
import 'dart:async';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart';
import 'package:astr/core/error/failure.dart';
import 'package:fpdart/fpdart.dart' show Either, left, right;
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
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
import 'package:timezone/timezone.dart' as tz;

import '../../../dashboard/presentation/providers/tonight_highlights_provider_test.dart'
    show Observer, dehradun, delhi;

const AstronomyProvenance _scripted = AstronomyProvenance(
    kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

/// A certified crossing of [kind] at [utc] (several with [more]).
AstronomyEventSlot crossing(AstronomyCrossingKind kind, DateTime utc, [List<DateTime> more = const <DateTime>[]]) =>
    AstronomyEventCrossings(<AstronomyCrossing>[
      AstronomyCrossing(kind, utc),
      for (final DateTime t in more) AstronomyCrossing(kind, t),
    ]);

/// An indeterminate slot: a span of the day could not be resolved.
const AstronomyEventSlot unknownSlot = AstronomyEventIndeterminate(AstronomyEventUncertainty.invalidSample);

/// A computed typed day on the UTC date of [on]. [rise] and [set] default to a
/// confirmed absence; an indeterminate slot makes the day incomplete; [whole]
/// is a confirmed whole day above or below the horizon; [peak] the day's
/// highest point.
AstronomyComputed<DailyAstronomyEvents> computedDay(DateTime on,
    {AstronomyEventSlot rise = const AstronomyEventAbsent(),
    AstronomyEventSlot set = const AstronomyEventAbsent(),
    AstronomyHorizonState? whole,
    DateTime? peak,
    AstronomyObserverSite? site,
    bool fixed = false}) {
  final DateTime start = DateTime.utc(on.year, on.month, on.day);
  final bool complete = rise is! AstronomyEventIndeterminate && set is! AstronomyEventIndeterminate;
  return AstronomyComputed<DailyAstronomyEvents>(
      DailyAstronomyEvents(
        startUtc: start,
        endUtc: start.add(const Duration(days: 1)),
        crossings: <AstronomyCrossing>[
          for (final AstronomyEventSlot slot in <AstronomyEventSlot>[rise, set])
            if (slot is AstronomyEventCrossings) ...slot.crossings,
        ],
        rise: rise,
        set: set,
        limitation: complete ? null : unknownSlot as AstronomyEventIndeterminate,
        wholeDayState: whole,
        peakAltitudeUtc: complete ? peak : null,
      ),
      site == null ? _scripted : provenanceFor(site, fixed: fixed));
}

/// Scripted provenance for [site], as the adapter reports it: the site and
/// the kind of target the day was calculated for.
AstronomyProvenance provenanceFor(AstronomyObserverSite site, {bool fixed = false}) => AstronomyProvenance(
    kernelSha256: 'scripted',
    timeSource: 'scripted',
    frame: 'scripted',
    targetIdentity: fixed ? AstronomyTargetIdentity.fixedDirection : AstronomyTargetIdentity.systemBarycentre,
    site: site);

/// [outcome] as the adapter would report it for [site]: a computed day with
/// no site of its own is given this one; anything else is returned as is.
AstronomyOutcome<DailyAstronomyEvents> forSite(AstronomyOutcome<DailyAstronomyEvents> outcome, AstronomyObserverSite site,
        {bool fixed = false}) =>
    outcome is AstronomyComputed<DailyAstronomyEvents> && outcome.provenance.site == null
        ? AstronomyComputed<DailyAstronomyEvents>(outcome.value, provenanceFor(site, fixed: fixed))
        : outcome;

/// A scripted sky. On the qualified seams a body rises at 06:00, peaks at
/// 12:00 and sets at 18:00 UTC on the date asked for, with the place's
/// latitude in the minute, so another place or date reads differently; a
/// stored direction rises at 08:06 and sets at 20:06 UTC. [outcome] replaces
/// every typed day. The night runs 18:00 to 06:00 UTC. A latitude in [hold]
/// waits for [release]; [fail] throws.
class ObjectSky extends Fake implements IQualifiedObservingEphemeris {
  ObjectSky({this.fail = false, this.noNight = false});

  bool fail;
  bool noNight;
  AstronomyOutcome<DailyAstronomyEvents>? outcome;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  int eventCalls = 0;
  int trajectoryCalls = 0;
  final List<({double ra, double dec, AstronomyObserverSite site})> fixedCalls =
      <({double ra, double dec, AstronomyObserverSite site})>[];
  final List<AstronomyObserverSite> bodySites = <AstronomyObserverSite>[];

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    eventCalls++;
    bodySites.add(site);
    await _gate(site.latitudeDegrees);
    if (outcome case final AstronomyOutcome<DailyAstronomyEvents> o) return forSite(o, site);
    final DateTime d = instant.toUtc();
    final int minute = site.latitudeDegrees.round() % 60;
    return computedDay(d,
        site: site,
        rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(d.year, d.month, d.day, 6, minute)),
        set: crossing(AstronomyCrossingKind.set, DateTime.utc(d.year, d.month, d.day, 18, minute)),
        peak: DateTime.utc(d.year, d.month, d.day, 12, minute));
  }

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedDailyEvents({
    required double ra,
    required double dec,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    eventCalls++;
    fixedCalls.add((ra: ra, dec: dec, site: site));
    await _gate(site.latitudeDegrees);
    if (outcome case final AstronomyOutcome<DailyAstronomyEvents> o) return forSite(o, site, fixed: true);
    final DateTime d = instant.toUtc();
    return computedDay(d,
        site: site,
        fixed: true,
        rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(d.year, d.month, d.day, 8, 6)),
        set: crossing(AstronomyCrossingKind.set, DateTime.utc(d.year, d.month, d.day, 20, 6)));
  }

  void release(double latitude) => hold.remove(latitude)!.complete();

  Future<void> _gate(double lat) async {
    final Completer<void>? gate = hold[lat];
    if (gate != null) await gate.future;
    if (fail) throw StateError('ephemeris unavailable');
  }

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  }) async {
    final (DateTime start, DateTime end) = ObservingNight.frame(tz.getLocation(site.timeZoneId), civilDate);
    final ObservingNight night = noNight
        ? NoNight(civilDate: civilDate, frameStart: start, frameEnd: end)
        : NightInterval(civilDate: civilDate, frameStart: start, frameEnd: end,
            start: DateTime.utc(civilDate.year, civilDate.month, civilDate.day, 18),
            end: DateTime.utc(civilDate.year, civilDate.month, civilDate.day + 1, 6),
            hasSunrise: true, hasSunset: true);
    return AstronomyComputed<ObservingNight>(night, provenanceFor(site));
  }

  Future<AstronomyOutcome<AstronomyTrajectory>> _trajectory(
    DateTime start, DateTime end, AstronomyObserverSite site, int? target,
    double Function(int minutes) altitude,
  ) async {
    trajectoryCalls++;
    final Completer<void>? gate = hold[site.latitudeDegrees];
    if (gate != null) await gate.future;
    if (fail) return const AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.kernelLoad, recoverable: true);
    const Duration step = Duration(minutes: 15);
    return AstronomyComputed<AstronomyTrajectory>(
      AstronomyTrajectory(startUtc: start.toUtc(), endUtc: end.toUtc(), step: step, samples: <AstronomyAltitudeSample>[
        for (DateTime at = start.toUtc(); !at.isAfter(end); at = at.add(step))
          (utc: at, altitudeDegrees: altitude(at.difference(start).inMinutes)),
      ]),
      AstronomyProvenance(kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted',
          targetIdentity: target == null ? AstronomyTargetIdentity.fixedDirection : AstronomyTargetIdentity.bodyCentre,
          targetNaifId: target, site: site),
    );
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) => _trajectory(start, end, site, JplObservingEphemeris.naifId(body),
      (int minutes) => body == CelestialBody.moon ? -5 : site.latitudeDegrees / 2 + minutes / 60);

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) => _trajectory(start, end, site, null, (int m) => 40 * math.sin(2 * math.pi * (m / 60 - 2.1) / 24));

}

/// A scripted position engine. The altitude is the place's latitude (a body)
/// or the stored declination (a fixed direction) and the azimuth is the day of
/// the asked time, so another place or date reads differently. A latitude in
/// [hold] waits for [release]; [failure] answers every ask with that failure,
/// and [boom] throws.
class ScriptedEngine implements IQualifiedAstroEngine {
  Failure? failure;
  bool boom = false;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  final List<({String kind, DateTime time, AstronomyObserverSite site})> asked =
      <({String kind, DateTime time, AstronomyObserverSite site})>[];

  void release(double latitude) => hold.remove(latitude)!.complete();

  Future<Either<Failure, CelestialPosition>> _answer(String kind, DateTime time, AstronomyObserverSite site,
      {required double altitude, CelestialBody? body}) async {
    asked.add((kind: kind, time: time, site: site));
    final Completer<void>? gate = hold[site.latitudeDegrees];
    if (gate != null) await gate.future;
    if (boom) throw StateError('engine exploded');
    if (failure != null) return left<Failure, CelestialPosition>(failure!);
    return right<Failure, CelestialPosition>(CelestialPosition(
        body: body,
        name: kind,
        time: time,
        altitude: altitude,
        azimuth: 100.0 + time.toUtc().day,
        distance: 1,
        magnitude: 0));
  }

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite(
          {required CelestialBody body, required DateTime time, required AstronomyObserverSite site}) =>
      _answer('body', time, site, altitude: site.latitudeDegrees, body: body);

  @override
  Future<Either<Failure, CelestialPosition>> getDeepSkyPositionForSite(
          {required double ra,
          required double dec,
          required String name,
          required DateTime time,
          required AstronomyObserverSite site}) =>
      _answer('fixed', time, site, altitude: dec);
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
  late ScriptedEngine engine;

  ProviderContainer containerFor({ObjectSky? script, Observer? who, List<CelestialObject>? objects, ScriptedEngine? positions}) {
    observer = who ?? Observer();
    sky = script ?? ObjectSky();
    engine = positions ?? ScriptedEngine();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => observer),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      qualifiedAstroEngineProvider.overrideWithValue(engine),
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

  CurrentInput<ObjectEvents> eventsOf(ProviderContainer c, CelestialObject o) => c.read(objectEventsStateProvider(ObjectEventsKey(o)));
  CurrentInput<VisibilityGraphData> graphOf(ProviderContainer c, String id) => c.read(visibilityGraphStateProvider(id));

  void keepAlive(ProviderContainer c, CelestialObject o) {
    c.listen<CurrentInput<ObjectEvents>>(objectEventsStateProvider(ObjectEventsKey(o)), (_, __) {});
  }

  void keepGraphAlive(ProviderContainer c, CelestialObject o) {
    c.listen<CurrentInput<VisibilityGraphData>>(visibilityGraphStateProvider(o.id), (_, __) {});
  }

  group('rise and set: the typed day', () {
    test('a body\'s day is keyed to the object, the place, its zone and height, and the local date', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final CurrentInput<ObjectEvents> events = eventsOf(c, mars);
      expect(events.hasValue, isTrue);
      expect(events.value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
      expect(events.value!.transit, DateTime.utc(2026, 10, 12, 12, 30));
      expect(events.value!.set, DateTime.utc(2026, 10, 12, 18, 30));
      expect(events.availability, Availability.available);
      expect(sky.bodySites.single.timeZoneId, 'Asia/Kolkata', reason: 'the shared site with its IANA zone');
      final ObserverInputKey key = c.read(objectEventsInputKeyProvider(ObjectEventsKey(mars)))!;
      expect(key.identity, '["Asia/Kolkata","mars","Mars",null,null]');
      expect(key.instant, DateTime.utc(2026, 10, 12), reason: 'the place\'s civil date');
      expect(key.astronomyHeight, isNotNull, reason: 'the effective height and its source are in the key');
      expect(key, isNot(c.read(objectEventsInputKeyProvider(ObjectEventsKey(sirius)))));
    });

    test('a pending selection is pending, not an empty day', () async {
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

    test('a fixed object\'s day is the qualified point-source boundary, never a curve interpolated at 0 degrees', () async {
      final ProviderContainer c = containerFor();
      c.listen<CurrentInput<ObjectEvents>>(objectEventsStateProvider(ObjectEventsKey(sirius)), (_, __) {});
      await settle();
      final ObjectEvents events = eventsOf(c, sirius).value!;
      expect(events.rise, DateTime.utc(2026, 10, 12, 8, 6));
      expect(events.set, DateTime.utc(2026, 10, 12, 20, 6));
      expect(sky.fixedCalls.single.ra, sirius.ra);
      expect(sky.fixedCalls.single.dec, sirius.dec);
      expect(sky.trajectoryCalls, 0, reason: 'no trajectory scan for the events');
      expect(c.read(objectEventsInputKeyProvider(ObjectEventsKey(sirius)))!.model, 'object-events-fixed-v2');
      observer.select(place: delhi);
      expect(eventsOf(c, sirius).hasValue, isFalse);
    });

    test('a certified rise stays beside an indeterminate set, distinct from a confirmed absence', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()
        ..outcome = computedDay(DateTime.utc(2026, 10, 12),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 12, 6, 30)), set: unknownSlot));
      keepAlive(c, mars);
      await settle();
      final CurrentInput<ObjectEvents> partial = eventsOf(c, mars);
      expect(partial.value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
      expect(partial.value!.computed!.set, isA<AstronomyEventIndeterminate>());
      expect(partial.value!.computed!.isComplete, isFalse);
      expect(partial.value!.transit, isNull, reason: 'a partial day has no daily peak');
      expect(partial.availability, Availability.partial);
      expect(partial.value!.recoverable, isFalse);

      sky.outcome = computedDay(DateTime.utc(2026, 10, 12),
          rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 12, 6, 30)));
      c.invalidate(objectEventsResultProvider(ObjectEventsKey(mars)));
      await settle();
      final CurrentInput<ObjectEvents> absent = eventsOf(c, mars);
      expect(absent.value!.computed!.set, isA<AstronomyEventAbsent>());
      expect(absent.availability, Availability.available);
    });

    test('an unsupported date, a height requirement and a final failure are each their own outcome', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      final Map<AstronomyOutcome<DailyAstronomyEvents>, Availability> cases = <AstronomyOutcome<DailyAstronomyEvents>, Availability>{
        const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation): Availability.missingCoverage,
        const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>(): Availability.unavailable,
        const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false): Availability.unavailable,
      };
      for (final MapEntry<AstronomyOutcome<DailyAstronomyEvents>, Availability> e in cases.entries) {
        sky.outcome = e.key;
        c.invalidate(objectEventsResultProvider(ObjectEventsKey(mars)));
        await settle();
        final CurrentInput<ObjectEvents> events = eventsOf(c, mars);
        expect(events.value!.day, same(e.key));
        expect(events.availability, e.value);
        expect(events.value!.rise, isNull);
        expect(events.value!.recoverable, isFalse, reason: '${e.key}');
      }
    });

    test('an exception that escapes the boundary is a calculation failure without Retry, never "never rises"', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(fail: true));
      keepAlive(c, mars);
      keepAlive(c, sirius);
      await settle();
      for (final CelestialObject o in <CelestialObject>[mars, sirius]) {
        final CurrentInput<ObjectEvents> events = eventsOf(c, o);
        expect(events.value!.day, isA<AstronomyFailure<DailyAstronomyEvents>>(), reason: o.id);
        expect(events.value!.recoverable, isFalse);
        expect(events.availability, Availability.unavailable);
      }
    });

    test('a recoverable failure recovers on a same-key retry and keeps its limitation quietly while it runs', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()
        ..outcome = const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true));
      keepAlive(c, mars);
      await settle();
      expect(eventsOf(c, mars).value!.recoverable, isTrue);
      sky.outcome = null;
      c.invalidate(objectEventsResultProvider(ObjectEventsKey(mars)));
      // While it runs, the limitation stays for the same key: no flicker.
      expect(eventsOf(c, mars).value!.recoverable, isTrue);
      await settle();
      final CurrentInput<ObjectEvents> recovered = eventsOf(c, mars);
      expect(recovered.value!.recoverable, isFalse);
      expect(recovered.value!.rise, DateTime.utc(2026, 10, 12, 6, 30));
    });

    test('an object with no sky position is unsupported input, not a calculation outcome, and not retryable', () async {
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

  group('consistent across selection changes (11-05 Task 2)', () {
    test('a day for another site, date or kind of target is never shown under the current key', () async {
      final ProviderContainer c = containerFor();
      keepAlive(c, mars);
      await settle();
      final AstronomyObserverSite site = c.read(astronomyObserverSiteProvider)!;
      const AstronomyObserverSite elsewhere =
          AstronomyObserverSite(latitudeDegrees: 28.6, longitudeDegrees: 77.2, timeZoneId: 'Asia/Kolkata');
      final Map<String, AstronomyOutcome<DailyAstronomyEvents>> wrong = <String, AstronomyOutcome<DailyAstronomyEvents>>{
        'another site': computedDay(DateTime.utc(2026, 10, 12),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 12, 6)), site: elsewhere),
        'another date': computedDay(DateTime.utc(2026, 10, 13),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 13, 6)), site: site),
        'a fixed direction for a planet': computedDay(DateTime.utc(2026, 10, 12),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 12, 6)), site: site, fixed: true),
      };
      for (final MapEntry<String, AstronomyOutcome<DailyAstronomyEvents>> e in wrong.entries) {
        sky.outcome = e.value;
        c.invalidate(objectEventsResultProvider(ObjectEventsKey(mars)));
        await settle();
        final ObjectEvents events = eventsOf(c, mars).value!;
        expect(events.day, isA<AstronomyFailure<DailyAstronomyEvents>>(), reason: e.key);
        expect(events.rise, isNull, reason: '${e.key}: no time is shown');
        expect(events.recoverable, isFalse, reason: '${e.key}: Retry cannot fix it');
      }
      expect(objectDayMismatch(computedDay(DateTime.utc(2026, 10, 12), site: site),
          site: site, instant: DateTime.utc(2026, 10, 12, 9), fixed: false), isNull);
    });

    test('a late day for a superseded date is dropped, and the new date is pending at once', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()..hold[dehradun.latitude] = Completer<void>());
      keepAlive(c, mars);
      keepAlive(c, sirius);
      await settle();
      observer.select(date: DateTime.utc(2026, 10, 14, 9));
      expect(eventsOf(c, mars).isLoading, isTrue);
      expect(eventsOf(c, sirius).isLoading, isTrue);
      // Both objects ask for the new date at the same place, so both wait.
      sky.release(dehradun.latitude);
      await settle();
      expect(eventsOf(c, mars).value!.rise, DateTime.utc(2026, 10, 14, 6, 30));
      expect(eventsOf(c, sirius).value!.rise, DateTime.utc(2026, 10, 14, 8, 6));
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
      keepGraphAlive(c, mars);
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'mars');
      expect(graph.hasValue, isTrue);
      expect(graph.value!.objectCurve.first.value, closeTo(dehradun.latitude / 2, 1e-9));
      final ObserverInputKey key = c.read(visibilityGraphInputKeyProvider('mars'))!;
      expect(key.identity, 'Asia/Kolkata|mars');
      expect(key, isNot(c.read(visibilityGraphInputKeyProvider('sirius'))));
    });

    test('a new place replaces the points in the first frame and a late reply for the old place is rejected', () async {
      final ProviderContainer c = containerFor(script: ObjectSky()..hold[dehradun.latitude] = Completer<void>());
      keepGraphAlive(c, mars);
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
      keepGraphAlive(c, mars);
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
      keepGraphAlive(c, mars);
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
      expect(graphOf(c, 'mars').value!.objectCurve.first.time.toUtc(), DateTime.utc(2026, 10, 14, 18));
    });

    test('same-key background work retains the qualified object curve', () async {
      final ProviderContainer c = containerFor();
      keepGraphAlive(c, mars);
      await settle();
      final VisibilityGraphData before = graphOf(c, 'mars').value!;
      sky.hold[dehradun.latitude] = Completer<void>();
      c.invalidate(visibilityGraphResultProvider('mars'));
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve, same(before.objectCurve));
      sky.release(dehradun.latitude);
      await settle();
      expect(graphOf(c, 'mars').value!.objectCurve, before.objectCurve);
    });

    test('a fixed object plots its own trajectory', () async {
      final ProviderContainer c = containerFor();
      keepGraphAlive(c, sirius);
      await settle();
      expect(graphOf(c, 'sirius').hasValue, isTrue);
      expect(graphOf(c, 'sirius').value!.objectCurve, isNotEmpty);
    });

    test('a night that does not exist is a confirmed no-night result, not a failure', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(noNight: true));
      keepGraphAlive(c, mars);
      await settle();
      final CurrentInput<VisibilityGraphData> graph = graphOf(c, 'mars');
      expect(graph.error, isA<NoObservingNight>());
      expect(graph.availability, Availability.confirmedAbsence);
      expect(canRetryCalculation(graph.error), isFalse);
    });

    test('a recoverable typed calculation failure is unavailable; a recovered retry clears it', () async {
      final ProviderContainer c = containerFor(script: ObjectSky(fail: true));
      keepGraphAlive(c, mars);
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
      keepGraphAlive(c, nameless);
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

  // 18-10: the sections of the detail page that depend on the observer, after
  // the identity. Each is keyed by exactly the inputs it reads; one failing
  // never hides another (D-12).
  group('detail sections: position, events and guidance (18-10)', () {
    CurrentInput<CatalogueObjectPosition> positionOf(ProviderContainer c, CelestialObject o) =>
        c.read(catalogueObjectPositionStateProvider(CatalogueObjectKey(o)));

    void keepPosition(ProviderContainer c, CelestialObject o) {
      c.listen<CurrentInput<CatalogueObjectPosition>>(catalogueObjectPositionStateProvider(CatalogueObjectKey(o)), (_, __) {});
    }

    test('a body\'s position is the engine\'s for the shared site, keyed to the place, height and instant', () async {
      final ProviderContainer c = containerFor();
      keepPosition(c, mars);
      expect(positionOf(c, mars).isLoading, isTrue, reason: 'pending in the first frame, never an empty value');
      await settle();
      final CurrentInput<CatalogueObjectPosition> position = positionOf(c, mars);
      expect(position.value!.altitudeDegrees, dehradun.latitude);
      expect(position.value!.azimuthDegrees, greaterThan(100));
      expect(position.availability, Availability.available);
      expect(engine.asked.single.kind, 'body');
      expect(engine.asked.single.site.timeZoneId, 'Asia/Kolkata');
      final ObserverInputKey live = c.read(catalogueObjectPositionInputKeyProvider(CatalogueObjectKey(mars)))!;
      expect(live.model, 'object-position-body-v1');
      expect(live.instant, isNull, reason: 'a live position refreshes under the same key, quietly');
      expect(live.astronomyHeight, isNotNull, reason: 'the effective height and its source are in the key');
      observer.select(date: DateTime.utc(2026, 10, 14, 21));
      final ObserverInputKey chosen = c.read(catalogueObjectPositionInputKeyProvider(CatalogueObjectKey(mars)))!;
      expect(chosen.instant, DateTime.utc(2026, 10, 14, 21), reason: 'a chosen time is part of the key');
      expect(chosen, isNot(live));
    });

    test('a stored direction is the engine\'s fixed direction, and an object with none is refused', () async {
      final ProviderContainer c = containerFor();
      keepPosition(c, sirius);
      await settle();
      expect(positionOf(c, sirius).value!.altitudeDegrees, sirius.dec);
      expect(engine.asked.single.kind, 'fixed');
      expect(c.read(catalogueObjectPositionInputKeyProvider(CatalogueObjectKey(sirius)))!.model, 'object-position-fixed-v1');

      keepPosition(c, nameless);
      await settle();
      final CurrentInput<CatalogueObjectPosition> none = positionOf(c, nameless);
      expect(none.error, isA<CataloguePositionRefused>());
      expect((none.error! as CataloguePositionRefused).limit, CataloguePositionLimit.noDirection);
      expect(none.retryable, isFalse);
      expect(engine.asked.length, 1, reason: 'an object with no direction is never asked of the engine');
    });

    test('a new place is pending in the first frame and the late reply for the old place is rejected', () async {
      final ProviderContainer c = containerFor(positions: ScriptedEngine()..hold[dehradun.latitude] = Completer<void>());
      keepPosition(c, mars);
      await settle();
      expect(positionOf(c, mars).isLoading, isTrue, reason: 'the first place is still calculating');
      observer.select(place: delhi);
      expect(positionOf(c, mars).isLoading, isTrue);
      expect(positionOf(c, mars).hasValue, isFalse);
      await settle();
      expect(positionOf(c, mars).value!.altitudeDegrees, delhi.latitude);
      engine.release(dehradun.latitude);
      await settle();
      expect(positionOf(c, mars).value!.altitudeDegrees, delhi.latitude, reason: 'the old place\'s reply never shows under the new one');
    });

    test('a new date is pending at once, a late reply for the old date is dropped, and a quiet reload keeps the value', () async {
      final ProviderContainer c = containerFor();
      keepPosition(c, mars);
      await settle();
      observer.select(date: DateTime.utc(2026, 10, 13, 21));
      await settle();
      expect(positionOf(c, mars).value!.azimuthDegrees, 113);
      engine.hold[dehradun.latitude] = Completer<void>();
      observer.select(date: DateTime.utc(2026, 10, 14, 21));
      final CurrentInput<CatalogueObjectPosition> first = positionOf(c, mars);
      expect(first.isLoading, isTrue);
      expect(first.hasValue, isFalse, reason: 'the 13th never appears under the 14th');
      engine.release(dehradun.latitude);
      await settle();
      expect(positionOf(c, mars).value!.azimuthDegrees, 114);
      // The same key asked again keeps its value while it runs.
      engine.hold[dehradun.latitude] = Completer<void>();
      c.invalidate(catalogueObjectPositionResultProvider(CatalogueObjectKey(mars)));
      expect(positionOf(c, mars).value!.azimuthDegrees, 114, reason: 'a same-key reload is quiet');
      expect(positionOf(c, mars).isLoading, isFalse);
      engine.release(dehradun.latitude);
      await settle();
    });

    test('an unsupported date, a missing verified height and a failure are each their own limit', () async {
      final ProviderContainer c = containerFor();
      keepPosition(c, mars);
      engine.failure = const AstroDateUnsupportedFailure(AstronomyCoverageLimit.earthRotation);
      await settle();
      CurrentInput<CatalogueObjectPosition> p = positionOf(c, mars);
      expect((p.error! as CataloguePositionRefused).limit, CataloguePositionLimit.dateNotSupported);
      expect(p.retryable, isFalse, reason: 'retrying cannot move the date');
      expect(CataloguePositionLimit.dateNotSupported.pill, 'Date not supported');

      engine.failure = const AstroVerifiedHeightRequiredFailure();
      c.invalidate(catalogueObjectPositionResultProvider(CatalogueObjectKey(mars)));
      await settle();
      p = positionOf(c, mars);
      expect((p.error! as CataloguePositionRefused).limit, CataloguePositionLimit.needsHeight);
      expect(p.retryable, isFalse);
      expect(CataloguePositionLimit.needsHeight.pill, 'Needs verified height');

      engine.failure = const AstroCalculationFailure('kernel', AstronomyFailureKind.kernelLoad, recoverable: false);
      c.invalidate(catalogueObjectPositionResultProvider(CatalogueObjectKey(mars)));
      await settle();
      p = positionOf(c, mars);
      expect((p.error! as CataloguePositionRefused).limit, CataloguePositionLimit.unavailable);
      expect(p.retryable, isFalse, reason: 'a failure that would fail again has no Retry');
    });

    test('an invalid kernel is recoverable: Retry offered, and a recovered answer clears it', () async {
      final ProviderContainer c = containerFor();
      keepPosition(c, mars);
      engine.failure = const AstroCalculationFailure('kernel', AstronomyFailureKind.kernelLoad, recoverable: true);
      await settle();
      final CurrentInput<CatalogueObjectPosition> failed = positionOf(c, mars);
      expect((failed.error! as CataloguePositionRefused).limit, CataloguePositionLimit.unavailable);
      expect(failed.retryable, isTrue);
      expect(failed.availability, Availability.unavailable);
      engine.failure = null;
      c.invalidate(catalogueObjectPositionResultProvider(CatalogueObjectKey(mars)));
      await settle();
      final CurrentInput<CatalogueObjectPosition> recovered = positionOf(c, mars);
      expect(recovered.hasValue, isTrue);
      expect(recovered.hasError, isFalse, reason: 'a recovered answer builds a fresh result');
    });

    test('an exception that escapes the engine is a calculation failure without Retry', () async {
      final ProviderContainer c = containerFor(positions: ScriptedEngine()..boom = true);
      keepPosition(c, mars);
      await settle();
      final CurrentInput<CatalogueObjectPosition> p = positionOf(c, mars);
      expect((p.error! as CataloguePositionRefused).limit, CataloguePositionLimit.unavailable);
      expect(p.retryable, isFalse);
    });

    test('a failing position never hides the events, and the guidance names the position\'s limit', () async {
      final ProviderContainer c = containerFor(positions: ScriptedEngine()..failure = const AstroVerifiedHeightRequiredFailure());
      c.listen<CatalogueDetailSections>(catalogueDetailSectionsProvider(const CatalogueObjectKey(mars)), (_, __) {});
      await settle();
      final CatalogueDetailSections sections = c.read(catalogueDetailSectionsProvider(const CatalogueObjectKey(mars)));
      expect(sections.position.hasValue, isFalse);
      expect(sections.events.hasValue, isTrue, reason: 'the events keep their own value');
      expect(sections.limit, CataloguePositionLimit.needsHeight);
      expect(sections.guidance.state, CatalogueGuidanceState.noPosition);
      expect(sections.guidance.limit, CataloguePositionLimit.needsHeight);
    });

    // WR-05: CelestialObject is equal by id, so a family keyed on the whole
    // object served the first object's position and guidance to a reloaded
    // object that kept its id but not its coordinates or brightness.
    test('an object reloaded under the same id with other content gets its own sections and its own engine request', () async {
      const CelestialObject first = CelestialObject(
          id: 'reloaded-x', name: 'First', type: CelestialType.star, iconPath: '', ra: 10, dec: 20);
      const CelestialObject second = CelestialObject(
          id: 'reloaded-x', name: 'Second', type: CelestialType.star, iconPath: '', magnitude: 3.4, ra: 30, dec: 40);
      final ProviderContainer c = containerFor();
      c.listen<CatalogueDetailSections>(catalogueDetailSectionsProvider(const CatalogueObjectKey(first)), (_, __) {});
      await settle();
      final CatalogueDetailSections one = c.read(catalogueDetailSectionsProvider(const CatalogueObjectKey(first)));
      expect(one.position.value!.altitudeDegrees, 20);
      expect(one.guidance.state, CatalogueGuidanceState.brightnessUnknown);
      c.listen<CatalogueDetailSections>(catalogueDetailSectionsProvider(const CatalogueObjectKey(second)), (_, __) {});
      await settle();
      final CatalogueDetailSections two = c.read(catalogueDetailSectionsProvider(const CatalogueObjectKey(second)));
      expect(two.position.value!.altitudeDegrees, 40, reason: 'the second object is placed from its own declination');
      expect(two.guidance.state, CatalogueGuidanceState.verdictPending, reason: 'and judged from its own magnitude');
      expect(engine.asked.length, 2, reason: 'the engine is asked for each object, not once');
      expect(one.events.key, isNot(two.events.key));
      expect(sky.fixedCalls.map((call) => (call.ra, call.dec)), [(10, 20), (30, 40)]);
    });

    test('CatalogueObjectKey is equal by what the providers read, not by the icon, and each field splits it', () {
      const CelestialObject base = CelestialObject(
          id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 10, dec: 20, ephemerisId: null);
      const CatalogueObjectKey key = CatalogueObjectKey(base);
      const CelestialObject otherIcon = CelestialObject(
          id: 'k', name: 'K', type: CelestialType.star, iconPath: 'b', magnitude: 1, ra: 10, dec: 20, ephemerisId: null);
      expect(const CatalogueObjectKey(otherIcon), key, reason: 'the icon path is not read, so it is not part of the key');
      expect(const CatalogueObjectKey(otherIcon).hashCode, key.hashCode);
      const List<CelestialObject> differing = <CelestialObject>[
        CelestialObject(id: 'k2', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 10, dec: 20),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.planet, iconPath: 'a', magnitude: 1, ra: 10, dec: 20),
        CelestialObject(id: 'k', name: 'Other', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 10, dec: 20),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 2, ra: 10, dec: 20),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', ra: 10, dec: 20),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 11, dec: 20),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 10, dec: 21),
        CelestialObject(id: 'k', name: 'K', type: CelestialType.star, iconPath: 'a', magnitude: 1, ra: 10, dec: 20, ephemerisId: 4),
      ];
      for (final CelestialObject o in differing) {
        expect(CatalogueObjectKey(o), isNot(key), reason: '$o differs from the base in one field the providers read');
      }
    });

    test('CelestialObject stays equal by id: the key exists so that the entity does not have to change', () {
      const CelestialObject a = CelestialObject(id: 'same', name: 'A', type: CelestialType.star, iconPath: '', ra: 1, dec: 2);
      const CelestialObject b = CelestialObject(id: 'same', name: 'B', type: CelestialType.planet, iconPath: 'x', magnitude: 3, ra: 9, dec: 8, ephemerisId: 4);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(const CatalogueObjectKey(a), isNot(const CatalogueObjectKey(b)));
    });

    test('guidance follows the position and the brightness: loading, no position, unknown, verdict pending', () {
      const CurrentInput<CatalogueObjectPosition> loading = CurrentInput<CatalogueObjectPosition>.pending(null);
      expect(catalogueGuidanceFor(loading, magnitude: -2).state, CatalogueGuidanceState.loading);
      final CurrentInput<CatalogueObjectPosition> placed = CurrentInput<CatalogueObjectPosition>.ready(
          null, CatalogueObjectPosition(instantUtc: DateTime.utc(2026), altitudeDegrees: 40, azimuthDegrees: 180));
      expect(catalogueGuidanceFor(placed, magnitude: null).state, CatalogueGuidanceState.brightnessUnknown);
      expect(catalogueGuidanceFor(placed, magnitude: 3.4).state, CatalogueGuidanceState.verdictPending);
      const CurrentInput<CatalogueObjectPosition> refused = CurrentInput<CatalogueObjectPosition>.failed(
          null, CataloguePositionRefused(CataloguePositionLimit.moon));
      expect(catalogueGuidanceFor(refused, magnitude: 3.4).state, CatalogueGuidanceState.noPosition);
      expect(catalogueGuidanceFor(refused, magnitude: 3.4).limit, CataloguePositionLimit.moon);
    });

    test('an identity with no object has the one limit of its family and nothing is pending or asked', () {
      expect(CataloguePositionLimit.forIdentity(ObjectFamily.artificialSatellite), CataloguePositionLimit.orbitNotVerified);
      expect(CataloguePositionLimit.orbitNotVerified.pill, 'Orbit accuracy not yet verified');
      expect(CataloguePositionLimit.forIdentity(ObjectFamily.smallBody), CataloguePositionLimit.orbitNotLoaded);
      expect(CataloguePositionLimit.forIdentity(ObjectFamily.star), CataloguePositionLimit.noDirection);
      expect(CataloguePositionLimit.forIdentity(ObjectFamily.deepSky), CataloguePositionLimit.noDirection);
      expect(CataloguePositionLimit.forIdentity(ObjectFamily.solarSystem, subtype: 'naturalSatellite'), CataloguePositionLimit.moon,
          reason: 'a moon never borrows its parent');
      expect(CataloguePositionLimit.moon.pill, 'Position not supported for moons');
      final CatalogueDetailSections sections =
          CatalogueDetailSections.identityOnly(CataloguePositionLimit.orbitNotVerified);
      expect(sections.position.isLoading, isFalse);
      expect(sections.events.isLoading, isFalse);
      expect(sections.events.error, isA<ObjectInputUnsupported>());
      expect(sections.limit, CataloguePositionLimit.orbitNotVerified);
      expect(sections.guidance.state, CatalogueGuidanceState.noPosition);
    });
  });
}
