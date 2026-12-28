// JplEventSource: declared coverage, the three distinct non-answers
// (unsupported date, empty period, failure), the overlap rule of
// ICelestialEventSource, ordering, and the registered finders end to end on the
// bundled DE442s kernel. The overlap rule is also pinned with fake finders of
// the instant-with-window kind, because Moon phases are informational (OQ-4A).
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/events/data/event_finder.dart';
import 'package:astr/features/events/data/finders/moon_phase_finder.dart';
import 'package:astr/features/events/data/finders/season_finder.dart';
import 'package:astr/features/events/data/jpl_event_source.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_coverage.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_source_outcome.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A finder that returns fixed events whatever span it is given and records the span it was asked for.
class _FixedFinder implements EventFinder {
  _FixedFinder(this.events, {this.kind = EventKind.instantWindow, this.margin = const Duration(hours: 12)});

  final List<CelestialEvent> events;
  @override
  final EventKind kind;
  final Duration margin;
  DateTime? askedStart;
  DateTime? askedEnd;

  @override
  Set<EventType> get types => <EventType>{for (final CelestialEvent e in events) e.type};

  @override
  Duration get windowMargin => margin;

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    askedStart = startUtc;
    askedEnd = endUtc;
    return events;
  }
}

class _ThrowingFinder implements EventFinder {
  @override
  Set<EventType> get types => const <EventType>{EventType.moonPhase};
  @override
  EventKind get kind => EventKind.informational;
  @override
  Duration get windowMargin => Duration.zero;
  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async =>
      throw const EventFinderException(CalculationFailure('The scan did not converge.'));
}

class _CrashingFinder extends _ThrowingFinder {
  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async =>
      throw StateError('boom');
}

class _NoKernelCoverage extends JplOperationCoverage {
  const _NoKernelCoverage();
  @override
  AstronomyCoverageLimit? kernelInstantLimit(SpkType2 kernel, DateTime utc, int? targetNaifId) =>
      AstronomyCoverageLimit.kernel;
}

CelestialEvent _fullMoonLike(DateTime occurrence) => CelestialEvent.instantWindow(
      id: 'fake-${occurrence.toIso8601String()}',
      type: EventType.moonPhase,
      name: 'Fake full Moon',
      occurrenceUtc: occurrence,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  JplEventSource source({List<EventFinder>? finders, JplOperationCoverage? coverage}) => JplEventSource(
        loadKernel: () async => kernel,
        finders: finders,
        operationCoverage: coverage ?? const JplOperationCoverage(),
      );

  group('coverage', () {
    test('declares the moon phase, equinox, solstice, opposition, greatest elongation, conjunction, lunar eclipse and solar eclipse types and no other', () {
      final EventCoverage coverage = source().coverage;
      expect(coverage.types, <EventType>{
        EventType.moonPhase,
        EventType.equinox,
        EventType.solstice,
        EventType.opposition,
        EventType.greatestElongation,
        EventType.conjunction,
        EventType.lunarEclipse,
        EventType.solarEclipse,
      });
      expect(coverage.startUtc, DateTime.utc(2000));
      expect(coverage.endUtc, LeapSeconds.verifiedUntil);
    });

    test('is the union of whatever finders are registered', () {
      expect(defaultEventFinders().expand((EventFinder f) => f.types).toSet(), source().coverage.types);
      expect(source(finders: <EventFinder>[const SeasonFinder()]).coverage.types,
          <EventType>{EventType.equinox, EventType.solstice});
    });
  });

  group('the three non-answers are distinct', () {
    test('a span past the verified leap-second limit is a time-scale limit, not an empty list', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(2027, 6, 30), endUtc: DateTime.utc(2027, 7, 2));
      expect(outcome, isA<EventsDateUnsupported>());
      expect((outcome as EventsDateUnsupported).limit, AstronomyCoverageLimit.utcTai);
    });

    test('a span that ends exactly at the verified limit is supported', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(2027, 6, 30), endUtc: LeapSeconds.verifiedUntil);
      expect(outcome, isA<EventsComputed>());
    });

    test('a span before 2000 is unsupported', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(1999, 12, 30), endUtc: DateTime.utc(2000, 1, 2));
      expect(outcome, isA<EventsDateUnsupported>());
      expect((outcome as EventsDateUnsupported).limit, AstronomyCoverageLimit.earthRotation);
    });

    test('a kernel that does not cover the instant is a kernel limit', () async {
      final EventSourceOutcome outcome = await source(coverage: const _NoKernelCoverage())
          .eventsBetween(startUtc: DateTime.utc(2026, 7), endUtc: DateTime.utc(2026, 8));
      expect(outcome, isA<EventsDateUnsupported>());
      expect((outcome as EventsDateUnsupported).limit, AstronomyCoverageLimit.kernel);
    });

    test('a quiet period inside the coverage is computed with no events', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(2026, 9, 16), endUtc: DateTime.utc(2026, 9, 17));
      expect(outcome, isA<EventsComputed>());
      expect((outcome as EventsComputed).events, isEmpty);
    });

    test('a kernel that fails to load is a recoverable failure', () async {
      final JplEventSource failing = JplEventSource(loadKernel: () async => throw Exception('disk'));
      final EventSourceOutcome outcome =
          await failing.eventsBetween(startUtc: DateTime.utc(2026, 7), endUtc: DateTime.utc(2026, 8));
      expect(outcome, isA<EventsFailure>());
      expect((outcome as EventsFailure).recoverable, isTrue);
      expect(outcome.failure, isA<CalculationFailure>());
    });

    test('a malformed kernel is a failure a retry cannot fix', () async {
      final JplEventSource failing = JplEventSource(loadKernel: () async => throw const FormatException('bad kernel'));
      final EventSourceOutcome outcome =
          await failing.eventsBetween(startUtc: DateTime.utc(2026, 7), endUtc: DateTime.utc(2026, 8));
      expect((outcome as EventsFailure).recoverable, isFalse);
    });

    test('a finder that fails with a typed failure is a failure carrying it', () async {
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[_ThrowingFinder()])
          .eventsBetween(startUtc: DateTime.utc(2026, 7), endUtc: DateTime.utc(2026, 8));
      expect(outcome, isA<EventsFailure>());
      expect((outcome as EventsFailure).failure.message, 'The scan did not converge.');
      expect(outcome.recoverable, isFalse);
    });

    test('an unexpected error in a finder is a failure, not a crash', () async {
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[_CrashingFinder()])
          .eventsBetween(startUtc: DateTime.utc(2026, 7), endUtc: DateTime.utc(2026, 8));
      expect(outcome, isA<EventsFailure>());
    });
  });

  group('the overlap rule', () {
    final DateTime start = DateTime.utc(2026, 7, 10);
    final DateTime end = DateTime.utc(2026, 7, 11);

    test('a finder is asked over the span widened by its window margin', () async {
      final _FixedFinder finder = _FixedFinder(<CelestialEvent>[]);
      await source(finders: <EventFinder>[finder]).eventsBetween(startUtc: start, endUtc: end);
      expect(finder.askedStart, start.subtract(const Duration(hours: 12)));
      expect(finder.askedEnd, end.add(const Duration(hours: 12)));
    });

    test('an event 6 hours before the span, whose 12 hour window reaches in, is returned; 13 hours before is not', () async {
      final CelestialEvent six = _fullMoonLike(start.subtract(const Duration(hours: 6)));
      final CelestialEvent thirteen = _fullMoonLike(start.subtract(const Duration(hours: 13)));
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[
        _FixedFinder(<CelestialEvent>[six, thirteen]),
      ]).eventsBetween(startUtc: start, endUtc: end);
      expect((outcome as EventsComputed).events, <CelestialEvent>[six]);
    });

    test('an event after the span, whose window reaches back in, is returned', () async {
      final CelestialEvent after = _fullMoonLike(end.add(const Duration(hours: 5)));
      final CelestialEvent tooLate = _fullMoonLike(end.add(const Duration(hours: 13)));
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[
        _FixedFinder(<CelestialEvent>[after, tooLate]),
      ]).eventsBetween(startUtc: start, endUtc: end);
      expect((outcome as EventsComputed).events, <CelestialEvent>[after]);
    });

    test('a window that ends exactly at the span start does not overlap (half-open)', () async {
      final CelestialEvent edge = _fullMoonLike(start.subtract(const Duration(hours: 12)));
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[
        _FixedFinder(<CelestialEvent>[edge]),
      ]).eventsBetween(startUtc: start, endUtc: end);
      expect((outcome as EventsComputed).events, isEmpty);
    });

    test('an informational event counts only when its own instant is in the span', () async {
      CelestialEvent info(DateTime at) => CelestialEvent.informational(
          id: 'info-${at.toIso8601String()}', type: EventType.equinox, name: 'Fake', occurrenceUtc: at);
      final CelestialEvent before = info(start.subtract(const Duration(hours: 1)));
      final CelestialEvent atStart = info(start);
      final CelestialEvent inside = info(start.add(const Duration(hours: 5)));
      final CelestialEvent atEnd = info(end);
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[
        _FixedFinder(<CelestialEvent>[before, atStart, inside, atEnd],
            kind: EventKind.informational, margin: Duration.zero),
      ]).eventsBetween(startUtc: start, endUtc: end);
      expect((outcome as EventsComputed).events, <CelestialEvent>[atStart, inside]);
    });

    test('results are sorted by occurrence whichever finder produced them', () async {
      final CelestialEvent late = _fullMoonLike(start.add(const Duration(hours: 20)));
      final CelestialEvent early = _fullMoonLike(start.add(const Duration(hours: 2)));
      final EventSourceOutcome outcome = await source(finders: <EventFinder>[
        _FixedFinder(<CelestialEvent>[late]),
        _FixedFinder(<CelestialEvent>[early]),
      ]).eventsBetween(startUtc: start, endUtc: end);
      expect((outcome as EventsComputed).events, <CelestialEvent>[early, late]);
    });
  });

  group('the registered finders on the bundled kernel', () {
    test('a span crossing the registered finders returns every kind, sorted', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(2026, 9, 18), endUtc: DateTime.utc(2026, 9, 28));
      final List<CelestialEvent> events = (outcome as EventsComputed).events;
      expect(events.map((CelestialEvent e) => e.name),
          <String>[
            'First Quarter',
            'September Equinox',
            'Neptune at opposition',
            'Moon and Neptune conjunction',
            'Full Moon',
          ]);
      expect(events.map((CelestialEvent e) => e.type), <EventType>[
        EventType.moonPhase,
        EventType.equinox,
        EventType.opposition,
        EventType.conjunction,
        EventType.moonPhase,
      ]);
      for (int i = 1; i < events.length; i++) {
        expect(events[i].occurrenceUtc.isAfter(events[i - 1].occurrenceUtc), isTrue);
      }
    });

    test('a Moon phase 1 hour before the span is not returned (informational), one at its start is', () async {
      final CelestialEvent full = ((await source().eventsBetween(
                  startUtc: DateTime.utc(2026, 7, 29), endUtc: DateTime.utc(2026, 7, 30))) as EventsComputed)
          .events
          .single;
      final EventSourceOutcome after = await source().eventsBetween(
          startUtc: full.occurrenceUtc.add(const Duration(hours: 1)), endUtc: full.occurrenceUtc.add(const Duration(hours: 5)));
      expect((after as EventsComputed).events, isEmpty);
      final EventSourceOutcome atStart = await source().eventsBetween(
          startUtc: full.occurrenceUtc, endUtc: full.occurrenceUtc.add(const Duration(hours: 5)));
      expect((atStart as EventsComputed).events, <CelestialEvent>[full]);
    });

    test('a lunar eclipse whose greatest instant is after the span but whose contact window reaches in is returned',
        () async {
      // The partial eclipse of 2026-08-28: U1 02:34 UTC, greatest 04:12 UTC.
      final EventSourceOutcome inside = await source()
          .eventsBetween(startUtc: DateTime.utc(2026, 8, 28, 2), endUtc: DateTime.utc(2026, 8, 28, 3));
      final List<CelestialEvent> events = (inside as EventsComputed).events;
      expect(events.map((CelestialEvent e) => e.name), <String>['Partial Lunar Eclipse']);
      expect(events.single.kind, EventKind.bounded);
      expect(events.single.occurrenceUtc.isAfter(DateTime.utc(2026, 8, 28, 3)), isTrue);
      // The window starts at the umbral contact, so a span that ends before it does not list the eclipse.
      final EventSourceOutcome before = await source()
          .eventsBetween(startUtc: DateTime.utc(2026, 8, 28, 1), endUtc: DateTime.utc(2026, 8, 28, 2));
      expect((before as EventsComputed).events, isEmpty);
    });

    test('a span reaching the last covered instant is computed', () async {
      final EventSourceOutcome outcome = await source()
          .eventsBetween(startUtc: DateTime.utc(2027, 6), endUtc: LeapSeconds.verifiedUntil);
      final List<CelestialEvent> events = (outcome as EventsComputed).events;
      expect(events.map((CelestialEvent e) => e.name), contains('June Solstice'));
      expect(events.every((CelestialEvent e) => e.occurrenceUtc.isBefore(LeapSeconds.verifiedUntil)), isTrue);
    });

    test('the same event comes back with the same id on a second request', () async {
      Future<List<CelestialEvent>> ask(DateTime s, DateTime e) async =>
          ((await source().eventsBetween(startUtc: s, endUtc: e)) as EventsComputed).events;
      final List<CelestialEvent> a = await ask(DateTime.utc(2026, 7), DateTime.utc(2026, 8));
      final List<CelestialEvent> b = await ask(DateTime.utc(2026, 7, 14), DateTime.utc(2026, 7, 30));
      for (final CelestialEvent e in b) {
        expect(a.contains(e), isTrue, reason: e.id);
      }
      expect(const MoonPhaseFinder().types, <EventType>{EventType.moonPhase});
    });
  });
}
