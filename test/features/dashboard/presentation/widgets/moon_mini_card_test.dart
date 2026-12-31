// MoonMiniCard maps the keyed moon phase onto the documented card, and never
// draws a moon it has not calculated for the selected time. The phase is
// geocentric: a new place keeps it, a new date replaces it in the same frame,
// and a late reply for the previous date is rejected. A missing phase says why
// in the card's own pill (D-03): a date outside the qualified range has no
// Retry; a failure a new attempt can fix has one. The place's typed Moon
// events never withhold the phase (D-01, D-10).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/presentation/widgets/celestial_trivia_card.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/celestial_detail_sheet.dart';
import 'package:astr/features/dashboard/presentation/widgets/moon_mini_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'conditions_card_test.dart' show ControlledSky;

const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

class Observer extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async => AstrContext(selectedDate: DateTime.utc(2025, 1, 1, 20), location: london);

  void select({GeoLocation? place, DateTime? date}) {
    final AstrContext now = state.requireValue;
    state = AsyncData<AstrContext>(AstrContext(
        selectedDate: date ?? now.selectedDate, location: place ?? now.location, isCurrentTime: false));
  }
}

/// Moon phases on demand: each requested time waits for its own reply.
class ControlledMoon extends Fake implements IAstroEngine {
  final Map<DateTime, Completer<Either<Failure, MoonPhaseInfo>>> requests =
      <DateTime, Completer<Either<Failure, MoonPhaseInfo>>>{};
  int calls = 0;

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) {
    calls++;
    return (requests[time.toUtc()] ??= Completer<Either<Failure, MoonPhaseInfo>>()).future;
  }

  /// Positions are not part of the phase; a provider that needs them gets none.
  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async =>
      const Left<Failure, CelestialPosition>(CalculationFailure('not used'));

  void reply(DateTime time, MoonPhaseInfo info) =>
      requests[time.toUtc()]!.complete(Right<Failure, MoonPhaseInfo>(info));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  setUpAll(() async {
    tz_data.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });

  Future<AstrMoonCard> pump(WidgetTester tester, CurrentInput<MoonPhaseInfo> value) async {
    await tester.pumpWidget(
        ProviderScope(child: MaterialApp(home: Scaffold(body: Center(child: MoonMiniCard(moon: value))))));
    return tester.widget<AstrMoonCard>(find.byType(AstrMoonCard));
  }

  /// The card's pill, or null when there is none.
  String? pill(WidgetTester tester) {
    final Finder found = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info);
    return found.evaluate().isEmpty ? null : tester.widget<AstrPill>(found).text;
  }

  Finder retry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');

  testWidgets('a calculated phase shows the moon, percentage and name', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(
        tester, const CurrentInput<MoonPhaseInfo>.ready(null, MoonPhaseInfo(illumination: 0.85, phaseAngle: 135)));
    expect(card.state, AstrDataState.data);
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('Waxing Gibbous'), findsOneWidget);
    expect(card.onPressed, isNotNull, reason: 'a press opens the Moon sheet');
  });

  testWidgets('while pending no calculated moon is drawn, only the decorative pulsing crescent',
      (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, const CurrentInput<MoonPhaseInfo>.pending(null));
    expect(card.state, AstrDataState.loading);
    expect(find.byType(AstrSpinner), findsOneWidget, reason: 'loading is announced as before');
    expect(find.text('Loading…'), findsOneWidget, reason: "on the name's line");
    final Image crescent = tester.widget<Image>(find.byType(Image));
    expect(crescent.excludeFromSemantics, isTrue, reason: 'the crescent is decoration');
    expect(find.descendant(of: find.byType(AstrMoonPulse), matching: find.byType(Image)), findsOneWidget);
    expect(find.bySemanticsLabel('Waning Crescent'), findsNothing);
    expect(find.text('New Moon'), findsNothing);
  });

  testWidgets('a failed ephemeris is unavailable, not a new moon, and says so in one pill',
      (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, CurrentInput<MoonPhaseInfo>.failed(null, Exception('x')));
    expect(card.state, AstrDataState.unavailable);
    expect(pill(tester), 'Not available');
    expect(find.bySemanticsLabel(RegExp('Moon phase not available')), findsOneWidget, reason: 'heard in full');
    expect(find.text('--%'), findsOneWidget, reason: 'the lit share is a placeholder, not a value');
    expect(find.bySemanticsLabel(RegExp('Illumination unavailable')), findsOneWidget);
    expect(find.text('Unavailable'), findsNothing, reason: 'no status word in place of the moon');
    final Opacity dim = tester.widget<Opacity>(find.ancestor(of: find.byType(Image), matching: find.byType(Opacity)).first);
    expect(dim.opacity, Mag.m2, reason: 'the new moon at the disabled role');
    expect(tester.widget<Image>(find.byType(Image)).excludeFromSemantics, isTrue);
    expect(find.text('New Moon'), findsNothing);
    expect(retry(), findsNothing, reason: 'an escaped exception is not recoverable');
  });

  testWidgets('an unsupported date says so in the pill, with no Retry', (WidgetTester tester) async {
    await pump(tester,
        const CurrentInput<MoonPhaseInfo>.failed(null, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
            availability: Availability.missingCoverage));
    expect(pill(tester), 'Not supported');
    expect(find.bySemanticsLabel(RegExp('Moon phase not supported for this date')), findsOneWidget);
    expect(find.text('Date not supported'), findsNothing);
    expect(retry(), findsNothing, reason: 'a coverage limit is not a transient outage');
  });

  testWidgets('a calculation that would fail again offers no Retry', (WidgetTester tester) async {
    await pump(
        tester,
        const CurrentInput<MoonPhaseInfo>.failed(
            null, AstroCalculationFailure('x', AstronomyFailureKind.calculation, recoverable: false)));
    expect(pill(tester), 'Not available');
    expect(retry(), findsNothing);
  });

  group('keyed phase on Home', () {
    late Observer observer;
    late ControlledMoon engine;

    Future<void> pumpHome(WidgetTester tester) async {
      observer = Observer();
      engine = ControlledMoon();
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => observer),
          astroEngineProvider.overrideWithValue(engine),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: Consumer(
                  builder: (BuildContext context, WidgetRef ref, _) =>
                      MoonMiniCard(moon: ref.watch(moonPhaseStateProvider))),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a new date drops the previous phase in its first frame and rejects the late reply',
        (WidgetTester tester) async {
      await pumpHome(tester);
      final DateTime a = DateTime.utc(2025, 1, 1, 20);
      final DateTime b = DateTime.utc(2025, 1, 8, 20);
      engine.reply(a, const MoonPhaseInfo(illumination: 0.02, phaseAngle: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('2%'), findsOneWidget);

      observer.select(date: b);
      await tester.pump();
      expect(find.text('2%'), findsNothing, reason: 'the old date phase must not show under the new date');
      expect(find.text('Waxing Crescent'), findsNothing);
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).state, AstrDataState.loading);

      engine.reply(b, const MoonPhaseInfo(illumination: 0.5, phaseAngle: 90));
      await tester.pump();
      await tester.pump();
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('First Quarter'), findsOneWidget);
    });

    testWidgets('a reply for a superseded date never paints over the current one', (WidgetTester tester) async {
      await pumpHome(tester);
      final DateTime a = DateTime.utc(2025, 1, 1, 20);
      final DateTime b = DateTime.utc(2025, 1, 8, 20);
      observer.select(date: b);
      await tester.pump();
      engine.reply(a, const MoonPhaseInfo(illumination: 0.02, phaseAngle: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('2%'), findsNothing);
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).state, AstrDataState.loading);
    });

    testWidgets('a new place at the same time keeps the geocentric phase without recalculating',
        (WidgetTester tester) async {
      await pumpHome(tester);
      engine.reply(DateTime.utc(2025, 1, 1, 20), const MoonPhaseInfo(illumination: 0.85, phaseAngle: 135));
      await tester.pump();
      await tester.pump();
      final int calls = engine.calls;
      observer.select(place: delhi);
      await tester.pump();
      expect(find.text('85%'), findsOneWidget, reason: 'the phase does not depend on the place');
      expect(engine.calls, calls);
    });

    testWidgets('a later minute in the same hour refreshes quietly', (WidgetTester tester) async {
      await pumpHome(tester);
      engine.reply(DateTime.utc(2025, 1, 1, 20), const MoonPhaseInfo(illumination: 0.85, phaseAngle: 135));
      await tester.pump();
      await tester.pump();
      observer.select(date: DateTime.utc(2025, 1, 1, 20, 1));
      await tester.pump();
      expect(find.text('85%'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
    });
  });

  // Task 2 (D-01, D-03, D-10, T-11-15): the phase at Home's real route on the
  // production engine. Its local cause, its own Retry, and its independence
  // from the place's typed Moon events and observer height.
  group('the phase beside the typed Moon day', () {
    late Observer observer;

    Future<ProviderContainer> pumpRoute(WidgetTester tester, IAstroEngine engine,
        {ControlledSky? sky, IQualifiedObservingEphemeris? events}) async {
      observer = Observer();
      final ControlledSky scripted = sky ?? ControlledSky();
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => observer),
          astroEngineProvider.overrideWithValue(engine),
          qualifiedObservingEphemerisProvider.overrideWithValue(events ?? scripted),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: Consumer(builder: (BuildContext context, WidgetRef ref, _) {
                // The day is watched as Home's conditions card watches it.
                ref.watch(dayEventSlotsStateProvider);
                return MoonMiniCard(moon: ref.watch(moonPhaseStateProvider));
              }),
            ),
          ),
        ),
      ));
      for (int i = 0; i < 6; i++) {
        await tester.pump();
      }
      return ProviderScope.containerOf(tester.element(find.byType(MoonMiniCard)));
    }

    testWidgets('the phase stays when the Moon day is unsupported, needs a height or failed',
        (WidgetTester tester) async {
      for (final AstronomyOutcome<DailyAstronomyEvents> day in <AstronomyOutcome<DailyAstronomyEvents>>[
        const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation),
        const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>(),
        const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true),
      ]) {
        final ControlledSky sky = ControlledSky();
        sky.outcomes[CelestialBody.moon] = day;
        final ControlledMoon engine = ControlledMoon();
        await tester.pumpWidget(const SizedBox.shrink());
        final ProviderContainer c = await pumpRoute(tester, engine, sky: sky);
        engine.reply(DateTime.utc(2025, 1, 1, 20), const MoonPhaseInfo(illumination: 0.85, phaseAngle: 135));
        for (int i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(c.read(dayEventSlotsStateProvider).value!.moon, same(day));
        expect(find.text('85%'), findsOneWidget, reason: 'the phase never waits for the Moon day: $day');
        expect(find.text('Waxing Gibbous'), findsOneWidget);
        expect(pill(tester), isNull);
        expect(retry(), findsNothing, reason: "the day's Retry is the times', not the phase's");
      }
    });

    testWidgets('past the Earth-rotation range the qualified phase stays while the Moon events are unsupported',
        (WidgetTester tester) async {
      // Midway between JplOperationCoverage.rotationEndUtc and
      // LeapSeconds.verifiedUntil: UTC-TAI is verified, Earth rotation is not.
      // The geocentric phase is supported; the topocentric Moon day is not.
      final DateTime rotationEnd = JplOperationCoverage.rotationEndUtc;
      final DateTime verifiedUntil = LeapSeconds.verifiedUntil;
      if (!rotationEnd.isBefore(verifiedUntil)) {
        // The two ends coincide (or rotation outlasts UTC-TAI): no date has
        // UTC-TAI verified and Earth rotation not, and the next test, which
        // reads LeapSeconds.verifiedUntil, covers the case.
        markTestSkipped('no date lies between the Earth-rotation end and the UTC-TAI end');
        return;
      }
      final DateTime between = rotationEnd.add(verifiedUntil.difference(rotationEnd) ~/ 2);
      expect(between.isAfter(rotationEnd) && between.isBefore(verifiedUntil), isTrue);
      final ProviderContainer c = await pumpRoute(tester, JplAstroEngine(loadKernel: () async => kernel),
          events: JplObservingEphemeris(loadKernel: () async => kernel));
      observer.select(date: between);
      for (int i = 0; i < 8; i++) {
        await tester.pump();
      }
      expect(c.read(dayEventSlotsStateProvider).value!.moon, isA<AstronomyDateUnsupported<DailyAstronomyEvents>>());
      final AstrMoonCard card = tester.widget<AstrMoonCard>(find.byType(AstrMoonCard));
      expect(card.state, AstrDataState.data, reason: 'the qualified phase stays');
      expect(find.textContaining('%'), findsOneWidget);
      expect(pill(tester), isNull);
    });

    testWidgets('a press opens the Moon sheet under the phase name, without Trivia', (WidgetTester tester) async {
      await pumpRoute(tester, JplAstroEngine(loadKernel: () async => kernel));
      for (int i = 0; i < 8; i++) {
        await tester.pump();
      }
      tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).onPressed!();
      await tester.pump();
      final CelestialDetailSheet sheet = tester.widget<CelestialDetailSheet>(find.byType(CelestialDetailSheet));
      expect(sheet.title, 'Moon');
      expect(sheet.subtitle, isNotNull);
      expect(find.byType(CelestialTriviaCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a date past verified time data is not supported, with no Retry, on the production engine',
        (WidgetTester tester) async {
      final ProviderContainer c = await pumpRoute(tester, JplAstroEngine(loadKernel: () async => kernel));
      observer.select(date: LeapSeconds.verifiedUntil.add(const Duration(days: 31, hours: 20)));
      for (int i = 0; i < 6; i++) {
        await tester.pump();
      }
      expect(c.read(moonPhaseStateProvider).availability, Availability.missingCoverage);
      expect(pill(tester), 'Not supported');
      expect(retry(), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Moon phase not supported for this date')), findsOneWidget);
      expect(tester.widget<Image>(find.byType(Image)).excludeFromSemantics, isTrue, reason: 'the dimmed moon is silent');
    });

    testWidgets('a kernel that could not be read offers one Retry that reruns the hour and recovers quietly',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int loads = 0;
      final Completer<SpkType2> second = Completer<SpkType2>();
      final JplAstroEngine engine = JplAstroEngine(loadKernel: () async {
        loads++;
        if (loads == 1) throw StateError('Kernel could not be read');
        return second.future;
      });
      final ProviderContainer c = await pumpRoute(tester, engine);
      expect(tester.takeException(), isNull, reason: 'the dimmed moon, the Retry and the pill fit the fixed card');
      expect(pill(tester), 'Not available');
      expect(retry(), findsOneWidget);
      final Rect note = tester.getRect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
      final Rect action = tester.getRect(retry());
      final Rect moon = tester.getRect(find.byType(Image));
      expect(action.overlaps(note), isFalse, reason: 'never over the pill');
      expect(action.center.dx, closeTo(moon.center.dx, 1), reason: 'on the dimmed moon');
      expect(action.center.dy, closeTo(moon.center.dy, 1));
      expect(action.bottom, lessThanOrEqualTo(note.top), reason: 'above the pill');

      await tester.tap(retry());
      await tester.pump();
      expect(loads, 2, reason: 'Retry reads the kernel again for the same hour');
      // While it runs the card is exactly its Loading variant.
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).retryBusy, isTrue);
      expect(find.byType(AstrMoonPulse), findsOneWidget, reason: 'the pulsing crescent');
      expect(find.text('Loading…'), findsOneWidget);
      expect(pill(tester), isNull, reason: 'no pill while loading');
      expect(retry(), findsNothing, reason: 'nothing to press twice');

      second.complete(kernel);
      for (int i = 0; i < 6; i++) {
        await tester.pump();
      }
      expect(c.read(moonPhaseStateProvider).value, isNotNull);
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).state, AstrDataState.data);
      expect(pill(tester), isNull, reason: 'the moon replaces the pill quietly');
      expect(retry(), findsNothing);
      semantics.dispose();
    });
  });
}
