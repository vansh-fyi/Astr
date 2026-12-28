// CR-01: the top-bar stepper selects the night the top bar names. The real
// shell is driven through a real AstrContextNotifier, and every press is
// checked against observingFrameDate(observer), the date every night provider
// keys on, from current-time mode at 22:00, at 08:00 and at 13:00.
import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/global_loading_provider.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/gps_reminder_store.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/context/presentation/providers/gps_reminder_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz;

const GeoLocation _london = GeoLocation(latitude: 51.5, longitude: -0.12, name: 'London');

class _LondonFix implements ILocationService {
  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() async => const Right<Failure, GeoLocation>(_london);
}

class _NoGeocoder implements IGeocodingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('geocoding is not used: the place is named');
}

class _Store implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

class _GpsStore implements GpsReminderStore {
  @override
  Future<GpsReminderSuppression?> read() async => null;
  @override
  Future<void> write(GpsReminderSuppression value) async {}
}

void main() {
  setUpAll(tz.initializeTimeZones);

  // The shell's range base is the phone date, so the clocks derive from the
  // real current date. London sits on the same civil date at these UTC hours.
  final DateTime base = DateTime.now();
  DateTime utcAt(int hour, [int dayOffset = 0]) => DateTime.utc(base.year, base.month, base.day + dayOffset, hour);
  String labelOf(DateTime civil) => DateFormat('MMM d').format(civil);
  DateTime civil(int dayOffset) => DateTime.utc(base.year, base.month, base.day + dayOffset);

  late ProviderContainer container;

  Future<void> pumpShell(WidgetTester tester, DateTime clock) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container = ProviderContainer(overrides: <Override>[
      locationServiceProvider.overrideWithValue(_LondonFix()),
      geocodingRepositoryProvider.overrideWithValue(_NoGeocoder()),
      lastLocationStoreProvider.overrideWithValue(_Store()),
      gpsReminderStoreProvider.overrideWithValue(_GpsStore()),
      locationServicesEnabledProvider.overrideWithValue(() async => true),
      observerClockProvider.overrideWithValue(() => clock),
      globalLoadingProvider.overrideWithValue(false),
    ]);
    final GoRouter router = GoRouter(initialLocation: '/a', routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
          builder: (BuildContext context, GoRouterState state, StatefulNavigationShell shell) =>
              ScaffoldWithNavBar(navigationShell: shell),
          branches: <StatefulShellBranch>[
            for (final String path in <String>['/a', '/b', '/c', '/d'])
              StatefulShellBranch(routes: <RouteBase>[
                GoRoute(path: path, builder: (BuildContext context, GoRouterState state) => Text('Page $path')),
              ]),
          ]),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp.router(routerConfig: router)));
    await container.read(astrContextProvider.future);
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }

  DateTime frame() => observingFrameDate(container.read(astrContextProvider).requireValue);
  String shown(WidgetTester tester) => tester.widget<AstrTopBar>(find.byType(AstrTopBar)).date;

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label));
    await tester.pump();
  }

  /// After a press the top bar names exactly the night the providers key on.
  void expectNamed(WidgetTester tester, DateTime night) {
    expect(frame(), night, reason: 'observingFrameDate is the selected night');
    expect(shown(tester), labelOf(night), reason: 'the top bar names that night');
  }

  group('current time at 22:00', () {
    testWidgets("next selects tomorrow's night and the bar names it", (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      expectNamed(tester, civil(0));
      await press(tester, 'Next day');
      expectNamed(tester, civil(1));
      await finish(tester);
    });

    testWidgets("previous selects yesterday's night (the one the old arithmetic skipped)", (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      await press(tester, 'Previous day');
      expectNamed(tester, civil(-1));
      await finish(tester);
    });

    testWidgets('consecutive presses move one night each, never repeating or skipping', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      for (int i = 1; i <= 3; i++) {
        await press(tester, 'Next day');
        expectNamed(tester, civil(i));
      }
      for (int i = 2; i >= -2; i--) {
        await press(tester, 'Previous day');
        expectNamed(tester, civil(i));
      }
      await finish(tester);
    });

    testWidgets('next then previous returns to the starting night', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      await press(tester, 'Next day');
      await press(tester, 'Previous day');
      expectNamed(tester, civil(0));
      await finish(tester);
    });
  });

  group('current time at 08:00 (the night in progress began yesterday evening)', () {
    testWidgets('the bar names the previous civil date', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(8));
      expectNamed(tester, civil(-1));
      await finish(tester);
    });

    testWidgets('next selects the night that begins this evening', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(8));
      await press(tester, 'Next day');
      expectNamed(tester, civil(0));
      await finish(tester);
    });

    testWidgets('previous selects the night before the night in progress', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(8));
      await press(tester, 'Previous day');
      expectNamed(tester, civil(-2));
      await finish(tester);
    });

    testWidgets('every press changes the night by exactly one', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(8));
      DateTime last = frame();
      for (int i = 0; i < 3; i++) {
        await press(tester, 'Next day');
        expect(frame().difference(last), const Duration(days: 1));
        expectNamed(tester, frame());
        last = frame();
      }
      for (int i = 0; i < 4; i++) {
        await press(tester, 'Previous day');
        expect(last.difference(frame()), const Duration(days: 1));
        expectNamed(tester, frame());
        last = frame();
      }
      await finish(tester);
    });
  });

  group('current time after noon', () {
    testWidgets('at 13:00 next and previous step one night from today', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(13));
      expectNamed(tester, civil(0));
      await press(tester, 'Next day');
      expectNamed(tester, civil(1));
      await press(tester, 'Previous day');
      await press(tester, 'Previous day');
      expectNamed(tester, civil(-1));
      await finish(tester);
    });
  });

  group('the selectable range is today plus or minus 10 (D-11)', () {
    const String toast = 'Choose a night within 10 days of today';

    Future<void> pressTimes(WidgetTester tester, String label, int times) async {
      for (int i = 0; i < times; i++) {
        await press(tester, label);
      }
    }

    testWidgets('next reaches plus 10 and refuses plus 11 with the unchanged toast words', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      await pressTimes(tester, 'Next day', 9);
      expectNamed(tester, civil(9));
      expect(find.text(toast), findsNothing);
      await press(tester, 'Next day');
      expectNamed(tester, civil(10));
      expect(find.text(toast), findsNothing);
      final int generation = container.read(astrContextProvider).requireValue.generation;
      await press(tester, 'Next day');
      expect(find.text(toast), findsOneWidget);
      expectNamed(tester, civil(10));
      expect(container.read(astrContextProvider).requireValue.generation, generation,
          reason: 'a refused step does not call updateDate');
      await tester.pump(const Duration(seconds: 10));
      await finish(tester);
    });

    testWidgets('previous reaches minus 10 and refuses minus 11 with the unchanged toast words', (WidgetTester tester) async {
      await pumpShell(tester, utcAt(22));
      await pressTimes(tester, 'Previous day', 10);
      expectNamed(tester, civil(-10));
      expect(find.text(toast), findsNothing);
      final int generation = container.read(astrContextProvider).requireValue.generation;
      await press(tester, 'Previous day');
      expect(find.text(toast), findsOneWidget);
      expectNamed(tester, civil(-10));
      expect(container.read(astrContextProvider).requireValue.generation, generation,
          reason: 'a refused step does not call updateDate');
      await tester.pump(const Duration(seconds: 10));
      await finish(tester);
    });
  });

  group('steppedNight range check (civil dates)', () {
    final DateTime first = DateTime(2026, 10, 2);
    final DateTime last = DateTime(2026, 10, 22);
    DateTime? step(DateTime displayed, int days) =>
        ScaffoldWithNavBar.steppedNight(displayed: displayed, days: days, first: first, last: last);

    test('the result is the evening instant of the stepped night', () {
      expect(step(DateTime.utc(2026, 10, 12), 1), DateTime(2026, 10, 13, 22));
      expect(step(DateTime.utc(2026, 10, 12), -1), DateTime(2026, 10, 11, 22));
    });

    test('the first and last allowed nights are both reachable (inclusive)', () {
      expect(step(DateTime.utc(2026, 10, 21), 1), DateTime(2026, 10, 22, 22), reason: 'last day, evening after a midnight last');
      expect(step(DateTime.utc(2026, 10, 3), -1), DateTime(2026, 10, 2, 22));
    });

    test('one night outside either end is refused', () {
      expect(step(DateTime.utc(2026, 10, 22), 1), isNull);
      expect(step(DateTime.utc(2026, 10, 2), -1), isNull);
    });

    test('a month boundary steps by calendar day', () {
      final DateTime? next = ScaffoldWithNavBar.steppedNight(
          displayed: DateTime.utc(2026, 10, 31), days: 1, first: DateTime(2026, 10, 15), last: DateTime(2026, 11, 10));
      expect(next, DateTime(2026, 11, 1, 22));
      final DateTime? back = ScaffoldWithNavBar.steppedNight(
          displayed: DateTime.utc(2026, 11, 1), days: -1, first: DateTime(2026, 10, 15), last: DateTime(2026, 11, 10));
      expect(back, DateTime(2026, 10, 31, 22));
    });
  });
}
