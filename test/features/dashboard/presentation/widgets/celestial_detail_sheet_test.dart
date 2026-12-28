// CelestialDetailSheet: the object's graph and readouts, and the day's rise
// and set times from the typed daily events (D-01 to D-03, D-10) through the
// real provider (`dayEventSlotsStateProvider`) into the shared
// AstrEventTimes. Each cell is a time or `--:--`; one note under the cells
// says why; a known time stays beside an absent, indeterminate or failed
// sibling. Times read in the observed place's zone (Delhi, UTC+5:30, against
// UTC instants).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/celestial_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../catalog/presentation/screens/object_detail_screen_test.dart'
    show FakeObjectDetailNotifier;
import '../../../catalog/presentation/providers/object_input_state_test.dart' show computedDay, crossing, unknownSlot;
import 'conditions_card_test.dart' show ControlledSky, FixedObserver;

const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
const GeoLocation tokyo = GeoLocation(latitude: 35.6762, longitude: 139.6503);
const GeoLocation greenwich = GeoLocation(latitude: 51.4779, longitude: -0.0015);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  setUpAll(() async {
    tz_data.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });
  const CelestialObject object = CelestialObject(
      id: 'jupiter',
      name: 'Jupiter',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/jupiter.png');

  /// [times] answers the object's events and [graph] its graph, each for the
  /// key it is asked for; the default graph failed. [sky] is the qualified
  /// observing boundary the typed day is read from, unless [events] replaces
  /// it (the production adapter).
  Future<void> host(
      WidgetTester tester, Future<Map<String, DateTime?>> Function() times,
      {VisibilityGraphData? graph,
      bool skyPending = false,
      ControlledSky? sky,
      IQualifiedObservingEphemeris? events,
      FixedObserver? selection,
      DateTime? now,
      Future<ObjectEvents> Function()? own,
      List<Override> extra = const <Override>[]}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ControlledSky scripted = sky ?? ControlledSky();
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          objectDetailNotifierProvider('jupiter').overrideWith(
              (StateNotifierProviderRef<ObjectDetailNotifier, ObjectDetailState>
                      ref) =>
                  FakeObjectDetailNotifier(object)),
          astrContextProvider.overrideWith(() => selection ?? FixedObserver(delhi)),
          locationOffsetLabelProvider.overrideWithValue('UTC+0'),
          qualifiedObservingEphemerisProvider.overrideWithValue(events ?? scripted),
          if (now != null) observerClockProvider.overrideWithValue(() => now),
          ...extra,
          objectEventsResultProvider(ObjectEventsKey(object)).overrideWith((Ref ref) async {
            final ObserverInputKey? key =
                ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(object)));
            try {
              // [own] answers the object's typed day directly.
              if (own != null) {
                return CurrentInput<ObjectEvents>.ready(key, await own(), availability: Availability.available);
              }
              final Map<String, DateTime?> t = await times();
              return CurrentInput<ObjectEvents>.ready(
                  key,
                  // The object's typed day: a listed time is a certified
                  // crossing or the day's peak; an unlisted one is absent.
                  ObjectEvents(computedDay(DateTime.utc(2025, 1, 1),
                      rise: t['rise'] == null
                          ? const AstronomyEventAbsent()
                          : crossing(AstronomyCrossingKind.rise, t['rise']!),
                      set: t['set'] == null
                          ? const AstronomyEventAbsent()
                          : crossing(AstronomyCrossingKind.set, t['set']!),
                      peak: t['transit'])),
                  availability: Availability.available);
            } on Object catch (error) {
              return CurrentInput<ObjectEvents>.failed(key, error,
                  availability: Availability.unavailable);
            }
          }),
          visibilityGraphResultProvider('jupiter').overrideWith((Ref ref) async {
            final ObserverInputKey? key =
                ref.watch(visibilityGraphInputKeyProvider('jupiter'));
            if (skyPending) return Completer<CurrentInput<VisibilityGraphData>>().future;
            return graph == null
                ? CurrentInput<VisibilityGraphData>.failed(key, StateError('down'),
                    availability: Availability.unavailable)
                : CurrentInput<VisibilityGraphData>.ready(key, graph,
                    availability: Availability.available);
          }),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: Scaffold(
                    body: CelestialDetailSheet(
                        objectId: 'jupiter',
                        title: 'Jupiter',
                        subtitle: 'Highest at 21:40'))))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(CelestialDetailSheet)));

  /// Lets the production adapter finish its search and the sheet rebuild.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  /// The cell under [label].
  AstrTimeCell timeCell(WidgetTester tester, String label) =>
      tester.widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)));

  /// What the cell under [label] shows.
  String cell(WidgetTester tester, String label) {
    final AstrTimeCell c = timeCell(tester, label);
    return c.state == AstrDataState.data ? (c.time ?? '--:--') : c.state == AstrDataState.loading ? 'Loading' : 'Unavailable';
  }

  /// The note under the cells, or null when there is none.
  String? note(WidgetTester tester) {
    final Finder pill =
        find.descendant(of: find.byType(AstrEventTimes), matching: find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
    return pill.evaluate().isEmpty ? null : tester.widget<AstrPill>(pill).text;
  }

  /// The one pill under the object's own TRANSIT and SET, or null.
  String? ownNote(WidgetTester tester) {
    final Iterable<AstrPill> pills = tester
        .widgetList<AstrPill>(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info))
        .where((AstrPill p) => find.descendant(of: find.byType(AstrEventTimes), matching: find.byWidget(p)).evaluate().isEmpty);
    return pills.isEmpty ? null : pills.single.text;
  }

  /// What the object's own readout under [label] shows: its value, or Loading.
  String own(WidgetTester tester, String label) {
    final AstrReadout r = tester.widgetList<AstrReadout>(find.byType(AstrReadout)).firstWhere((AstrReadout r) => r.label == label);
    return r.state == AstrDataState.loading ? 'Loading' : r.value ?? '';
  }

  /// The Retry beside the object's own pill, if any.
  Finder ownRetry() => find.byWidgetPredicate((Widget w) =>
      w is AstrBusyAction &&
      w.label == 'Retry' &&
      w.icon != null &&
      find.descendant(of: find.byType(AstrEventTimes), matching: find.byWidget(w)).evaluate().isEmpty);

  /// Inside the sheet's RISE AND SET times; the graph has its own status.
  Finder inTimes(Finder finder) => find.descendant(of: find.byType(AstrEventTimes), matching: finder);

  /// The times Retry beside the note, if any.
  Finder retry() => inTimes(find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry'));

  /// The four cells show nothing but a time or `--:--`, never words.
  void onlyTimesOrDashes(WidgetTester tester) {
    expect(find.byType(AstrTimeCell), findsNWidgets(4), reason: 'the four cells are always there');
    for (final String label in <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']) {
      expect(cell(tester, label), matches(RegExp(r'^(\d\d:\d\d(, \d\d:\d\d)*|--:--)$')), reason: label);
    }
    for (final String text in <String>['Unavailable', 'No set today', 'No set on this date', 'Date not supported']) {
      expect(inTimes(find.text(text)), findsNothing, reason: '$text is never drawn in a cell');
    }
  }

  testWidgets(
      'uses the sheet, the shared event times and three readouts without a fabricated verdict',
      (WidgetTester tester) async {
    await host(
        tester,
        () async => <String, DateTime?>{
              'transit': DateTime.utc(2026, 10, 12, 16, 10),
              'set': DateTime.utc(2026, 10, 12, 20, 30)
            });
    expect(find.byType(AstrSheet), findsOneWidget);
    expect(find.text('Jupiter'), findsOneWidget);
    expect(find.text('Highest at 21:40'), findsOneWidget);
    // The four times sit under the graph with no section header, and the
    // sheet has no time-zone readout (owner decision, 6 December 2026).
    expect(find.text('RISE AND SET'), findsNothing);
    expect(find.byType(AstrEventTimes), findsOneWidget);
    expect(find.byType(AstrTimeCell), findsNWidgets(4));
    expect(find.byType(AstrReadout), findsNWidgets(2));
    expect(find.text('TRANSIT'), findsOneWidget);
    expect(find.text('21:40'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);
    expect(find.text('SET'), findsOneWidget);
    expect(find.text('TIMEZONE'), findsNothing);
    expect(find.text('UTC+0'), findsNothing);
    expect(find.text('Excellent'), findsNothing);
    expect(find.text('OBSERVING CONDITIONS'), findsNothing);
  });
  testWidgets('pending transit and set are loading readouts',
      (WidgetTester tester) async {
    await host(tester, () => Completer<Map<String, DateTime?>>().future);
    final List<AstrReadout> cells =
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).toList();
    expect(
        cells.every((AstrReadout cell) => cell.state == AstrDataState.loading),
        isTrue);
  });
  group('the object\'s own TRANSIT and SET (11-05)', () {
    ObjectEvents day({AstronomyEventSlot set = const AstronomyEventAbsent(), AstronomyHorizonState? whole, DateTime? peak}) =>
        ObjectEvents(computedDay(DateTime.utc(2026, 10, 12),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 10, 12, 8)), set: set, whole: whole, peak: peak));

    testWidgets('a failed calculation is --:-- with one plain pill, never words in the readouts', (WidgetTester tester) async {
      await host(tester, () async => throw StateError('offline'));
      expect(own(tester, 'TRANSIT'), '--:--');
      expect(own(tester, 'SET'), '--:--');
      expect(ownNote(tester), 'Transit and set unavailable on this date');
      expect(find.text('Times unavailable'), findsNothing);
      expect(ownRetry(), findsNothing, reason: 'an escaped failure would fail again');
    });

    testWidgets('a confirmed absent set is stated in plain words beside a certified transit', (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{}, own: () async => day(peak: DateTime.utc(2026, 10, 12, 16, 10)));
      expect(own(tester, 'TRANSIT'), '21:40');
      expect(own(tester, 'SET'), '--:--');
      expect(ownNote(tester), "Jupiter doesn't set on this date");
    });

    testWidgets('an indeterminate set is unavailable, never an absence', (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{}, own: () async => day(set: unknownSlot));
      expect(own(tester, 'SET'), '--:--');
      expect(ownNote(tester), 'Transit and set unavailable on this date', reason: 'an incomplete day has no peak either');
      expect(find.textContaining("doesn't"), findsNothing);
    });

    testWidgets('a confirmed whole day above the horizon says so', (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{},
          own: () async => ObjectEvents(computedDay(DateTime.utc(2026, 10, 12),
              whole: AstronomyHorizonState.alwaysAbove, peak: DateTime.utc(2026, 10, 12, 16, 10))));
      expect(own(tester, 'TRANSIT'), '21:40');
      expect(ownNote(tester), 'Jupiter stays up all day on this date');
    });

    testWidgets('an unsupported date, a height requirement and no sky position have their own words and no Retry',
        (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{},
          own: () async => const ObjectEvents(AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel)));
      expect(ownNote(tester), 'Transit and set not supported for this date');
      expect(ownRetry(), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await host(tester, () async => <String, DateTime?>{},
          own: () async => const ObjectEvents(AstronomyVerifiedHeightRequired<DailyAstronomyEvents>()));
      expect(ownNote(tester), 'Transit and set need a verified observer height');
      await tester.pumpWidget(const SizedBox());
      await host(tester, () async => throw const ObjectInputUnsupported('Jupiter'));
      expect(ownNote(tester), 'Transit and set need a sky position');
      expect(ownRetry(), findsNothing);
    });

    testWidgets('a recoverable failure offers the small Retry; while it runs the readouts are Loading, then recover',
        (WidgetTester tester) async {
      Completer<ObjectEvents>? gate;
      await host(tester, () async => <String, DateTime?>{}, own: () {
        final Completer<ObjectEvents>? g = gate;
        if (g != null) return g.future;
        return Future<ObjectEvents>.value(const ObjectEvents(
            AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true)));
      });
      expect(ownNote(tester), 'Transit and set unavailable on this date');
      expect(ownRetry(), findsOneWidget);
      expect(tester.widget<AstrBusyAction>(ownRetry()).icon, isNotNull, reason: 'the small replay icon');
      gate = Completer<ObjectEvents>();
      await tester.tap(ownRetry());
      await tester.pump();
      expect(own(tester, 'TRANSIT'), 'Loading');
      expect(own(tester, 'SET'), 'Loading');
      expect(ownNote(tester), isNull);
      expect(ownRetry(), findsNothing, reason: 'nothing to press twice');
      gate.complete(day(peak: DateTime.utc(2026, 10, 12, 16, 10)));
      await settle(tester);
      expect(own(tester, 'TRANSIT'), '21:40');
      expect(ownRetry(), findsNothing);
    });
  });

  group('rise and set from the typed day', () {
    testWidgets('certified times read in the observed place time zone, with no note',
        (WidgetTester tester) async {
      // ControlledSky: rise 06:00 and set 18:00 UTC on 1 January, for both
      // bodies; Delhi is UTC+5:30.
      await host(tester, () async => <String, DateTime?>{});
      expect(cell(tester, 'SUNRISE'), '11:30');
      expect(cell(tester, 'SUNSET'), '23:30');
      expect(cell(tester, 'MOONRISE'), '11:30');
      expect(cell(tester, 'MOONSET'), '23:30');
      expect(note(tester), isNull);
      expect(retry(), findsNothing);
    });

    testWidgets('the times do not depend on the graph: a failed or pending graph keeps them',
        (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{}, skyPending: true);
      expect(cell(tester, 'MOONRISE'), '11:30', reason: 'the graph never withholds the typed day');
      expect(note(tester), isNull);
    });

    testWidgets('a pending day is four loading cells, never --:-- and no note', (WidgetTester tester) async {
      final ControlledSky sky = ControlledSky()..gate = Completer<void>();
      await host(tester, () async => <String, DateTime?>{}, sky: sky);
      for (final String label in <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']) {
        expect(cell(tester, label), 'Loading', reason: label);
      }
      expect(inTimes(find.text('--:--')), findsNothing);
      expect(note(tester), isNull);
      sky.gate!.complete();
      await settle(tester);
      expect(cell(tester, 'MOONSET'), '23:30');
    });

    testWidgets('a certified moonrise stays beside an indeterminate moonset', (WidgetTester tester) async {
      final ControlledSky sky = ControlledSky();
      final AstronomyCrossing rise = AstronomyCrossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 8));
      sky.outcomes[CelestialBody.moon] = AstronomyComputed<DailyAstronomyEvents>(
          DailyAstronomyEvents(
            startUtc: DateTime.utc(2024, 12, 31, 18, 30),
            endUtc: DateTime.utc(2025, 1, 1, 18, 30),
            crossings: <AstronomyCrossing>[rise],
            rise: AstronomyEventCrossings(<AstronomyCrossing>[rise]),
            set: const AstronomyEventIndeterminate(AstronomyEventUncertainty.insufficientExclusion),
          ),
          const AstronomyProvenance(
              kernelSha256: 'scripted',
              timeSource: 'scripted',
              frame: 'scripted',
              targetIdentity: AstronomyTargetIdentity.bodyCentre));
      await host(tester, () async => <String, DateTime?>{}, sky: sky);
      expect(cell(tester, 'MOONRISE'), '13:30', reason: 'the certified rise, in Delhi time');
      expect(cell(tester, 'MOONSET'), '--:--');
      expect(timeCell(tester, 'MOONSET').spoken, isNull, reason: 'heard as Unavailable, never as an absence');
      expect(cell(tester, 'SUNRISE'), '11:30', reason: 'the Sun is its own operation');
      expect(note(tester), matches(RegExp(r'^Moonset unavailable (today|on this date)$')));
      expect(inTimes(find.textContaining("doesn't")), findsNothing, reason: 'indeterminate is not absence');
      expect(retry(), findsNothing, reason: 'deterministic uncertainty has no Retry');
      onlyTimesOrDashes(tester);
    });

    testWidgets('the production adapter: Tokyo moonrise with a confirmed absent moonset',
        (WidgetTester tester) async {
      // Tokyo, 24 July 2026: the Moon rises and does not set in the civil day
      // (phase11_event_reference.json, "Tokyo Moon rise only").
      await host(tester, () async => <String, DateTime?>{},
          selection: FixedObserver(tokyo, date: DateTime.utc(2026, 7, 24, 3), current: false),
          events: JplObservingEphemeris(loadKernel: () async => kernel),
          now: DateTime.utc(2026, 7, 23, 16, 30));
      await settle(tester);
      final DailyAstronomyEvents moon =
          (container(tester).read(dayEventSlotsStateProvider).value!.moon as AstronomyComputed<DailyAstronomyEvents>)
              .value;
      expect(moon.set, isA<AstronomyEventAbsent>());
      final DateTime rise = (moon.rise as AstronomyEventCrossings).crossings.single.utc.add(const Duration(hours: 9));
      expect(cell(tester, 'MOONRISE'),
          '${rise.hour.toString().padLeft(2, '0')}:${rise.minute.toString().padLeft(2, '0')}',
          reason: 'the certified rise in Tokyo time (UTC+9)');
      expect(cell(tester, 'MOONSET'), '--:--');
      expect(timeCell(tester, 'MOONSET').spoken, 'No set today',
          reason: "01:30 on 24 July in Tokyo: the place's own today");
      expect(note(tester), "The Moon doesn't set today");
      onlyTimesOrDashes(tester);
    });
  });

  // Task 2 (D-03, D-10): the local cause of each missing time, a whole failed
  // day, a same-key Retry and a new place or date, at the sheet itself.
  group('local causes, Retry and current input', () {
    testWidgets('an unsupported Moon day keeps the certified Sun with one note and no Retry',
        (WidgetTester tester) async {
      final ControlledSky sky = ControlledSky();
      sky.outcomes[CelestialBody.moon] =
          const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel);
      await host(tester, () async => <String, DateTime?>{}, sky: sky);
      expect(cell(tester, 'SUNRISE'), '11:30');
      expect(cell(tester, 'SUNSET'), '23:30');
      expect(cell(tester, 'MOONRISE'), '--:--');
      expect(cell(tester, 'MOONSET'), '--:--');
      expect(note(tester), 'Moonrise and moonset not supported for this date');
      expect(retry(), findsNothing);
      onlyTimesOrDashes(tester);
    });

    testWidgets('a date past the qualified range on the production adapter keeps the sheet, with no Retry',
        (WidgetTester tester) async {
      // Two days past the end of the Earth-rotation dates.
      final DateTime past = JplOperationCoverage.rotationEndUtc.add(const Duration(days: 2));
      // The sheet writes the transit in Greenwich time, which is summer time on this date.
      final tz.TZDateTime transit = tz.TZDateTime.from(past.add(const Duration(hours: 12)), tz.getLocation('Europe/London'));
      final String transitText =
          '${transit.hour.toString().padLeft(2, '0')}:${transit.minute.toString().padLeft(2, '0')}';
      await host(tester, () async => <String, DateTime?>{'transit': past.add(const Duration(hours: 12))},
          selection: FixedObserver(greenwich, date: past.add(const Duration(hours: 20)), current: false),
          events: JplObservingEphemeris(loadKernel: () async => kernel));
      await settle(tester);
      expect(inTimes(find.text('--:--')), findsNWidgets(4));
      expect(note(tester), 'Rise and set times not supported for this date');
      expect(retry(), findsNothing);
      expect(find.text(transitText), findsOneWidget, reason: 'the object transit stays');
    });

    testWidgets('a verified height requirement is local and keeps the object readouts',
        (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{'transit': DateTime.utc(2023, 12, 1, 12)},
          selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 12), current: false),
          events: JplObservingEphemeris(loadKernel: () async => kernel),
          extra: <Override>[
            astronomyObserverSiteProvider.overrideWithValue(const AstronomyObserverSite(
                latitudeDegrees: 51.4779,
                longitudeDegrees: -0.0015,
                timeZoneId: 'Europe/London',
                isGroundSite: false)),
          ]);
      await settle(tester);
      expect(inTimes(find.text('--:--')), findsNWidgets(4));
      expect(note(tester), 'Rise and set times need a verified observer height');
      expect(retry(), findsNothing);
      expect(find.text('12:00'), findsOneWidget, reason: 'the transit does not wait for the height');
    });

    testWidgets('a whole failed day keeps four --:-- cells and one note, never a status block',
        (WidgetTester tester) async {
      await host(tester, () async => <String, DateTime?>{'transit': DateTime.utc(2025, 1, 1, 16, 10)},
          extra: <Override>[
            dayEventSlotsResultProvider.overrideWith((Ref ref) async => throw StateError('boundary down')),
          ]);
      await settle(tester);
      expect(inTimes(find.text('--:--')), findsNWidgets(4));
      expect(note(tester), matches(RegExp(r'^Rise and set times unavailable (today|on this date)$')));
      expect(inTimes(find.byType(AstrStatus)), findsNothing);
      expect(retry(), findsNothing, reason: 'an escaped exception is not recoverable');
      expect(find.text('21:40'), findsOneWidget, reason: 'the transit stays');
      onlyTimesOrDashes(tester);
    });

    testWidgets('a recoverable Moon failure keeps the Sun and readouts, and the times load during one Retry',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final ControlledSky sky = ControlledSky();
      sky.outcomes[CelestialBody.moon] = const AstronomyFailure<DailyAstronomyEvents>(
          AstronomyFailureKind.kernelLoad, recoverable: true);
      await host(tester, () async => <String, DateTime?>{'transit': DateTime.utc(2025, 1, 1, 16, 10)}, sky: sky);
      expect(cell(tester, 'SUNRISE'), '11:30');
      expect(note(tester), matches(RegExp(r'^Moonrise and moonset unavailable (today|on this date)$')));
      expect(retry(), findsOneWidget);
      expect(find.descendant(of: find.byType(AstrTimeCell), matching: find.text('Retry')), findsNothing);
      final Finder label = inTimes(find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.label == 'Retry'));

      sky.outcomes.clear();
      sky.gate = Completer<void>();
      final int calls = sky.eventCalls;
      await tester.tap(label);
      await tester.pump();
      // While it runs the times are exactly their Loading variant.
      expect(cell(tester, 'SUNRISE'), 'Loading');
      expect(cell(tester, 'MOONRISE'), 'Loading', reason: 'no invented time');
      expect(note(tester), isNull, reason: 'no note while loading');
      expect(retry(), findsNothing, reason: 'nothing to press twice');
      expect(find.text('21:40'), findsOneWidget, reason: 'the transit readout stays');
      expect(sky.eventCalls, calls + 2, reason: 'one rerun of the same key, two bodies');

      sky.gate!.complete();
      await settle(tester);
      expect(cell(tester, 'MOONRISE'), '11:30');
      expect(note(tester), isNull, reason: 'the times replace the note quietly');
      expect(retry(), findsNothing);
      semantics.dispose();
    });

    testWidgets('a new date clears the previous times in its first frame and drops the late reply',
        (WidgetTester tester) async {
      final FixedObserver selection = FixedObserver(delhi);
      final ControlledSky sky = ControlledSky();
      await host(tester, () async => <String, DateTime?>{}, sky: sky, selection: selection);
      expect(cell(tester, 'MOONRISE'), '11:30');

      sky.gate = Completer<void>();
      selection.selectDate(DateTime.utc(2025, 1, 8, 20));
      await tester.pump();
      expect(find.text('11:30'), findsNothing, reason: "the old date's times never show under the new date");
      expect(cell(tester, 'MOONRISE'), 'Loading');
      expect(note(tester), isNull);
      sky.gate!.complete();
      await settle(tester);
      expect(cell(tester, 'MOONRISE'), '11:37', reason: '06:07 UTC on 8 January, in Delhi');
    });

    testWidgets('a new place clears the times at once and a superseded place never paints',
        (WidgetTester tester) async {
      final FixedObserver selection = FixedObserver(delhi);
      final ControlledSky sky = ControlledSky();
      await host(tester, () async => <String, DateTime?>{}, sky: sky, selection: selection);
      expect(cell(tester, 'SUNRISE'), '11:30');

      sky.hold[tokyo.latitude] = Completer<void>();
      selection.select(tokyo);
      await tester.pump();
      expect(find.text('11:30'), findsNothing);
      expect(cell(tester, 'SUNRISE'), 'Loading');
      selection.select(delhi);
      await tester.pump();
      sky.release(tokyo.latitude);
      await settle(tester);
      expect(find.text('15:00'), findsNothing, reason: "Tokyo's late reply is never shown under Delhi");
      expect(cell(tester, 'SUNRISE'), '11:30');
    });
  });
}
