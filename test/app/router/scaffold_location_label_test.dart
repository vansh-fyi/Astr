// The header names the place by its origin, so a picked place is never
// labelled as the current location and no colour has to carry the meaning.
import 'dart:async';

import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/global_loading_provider.dart';
import 'package:astr/features/context/data/gps_reminder_store.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/gps_reminder_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../features/profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy;

class _Pending extends AstrContextNotifier {
  @override
  Future<AstrContext> build() => Completer<AstrContext>().future;
}

class _NoLast implements LastLocationStore {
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
  final DateTime tInstant = DateTime.utc(2026, 10, 11, 20);
  AstrContext at(SelectionOrigin origin, {String? name}) => AstrContext(
      selectedDate: tInstant, location: GeoLocation(latitude: 1, longitude: 2, placeName: name), origin: origin);

  test('a fresh fix is the current location', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.currentFix, name: 'Greenwich')), 'Current Location');
  });

  test('a picked place shows its name, and never claims to be current', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.manual, name: 'Tromsø')), 'Tromsø');
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.manual)), 'Selected location');
  });

  test('a stored fix is labelled as last known until named', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.lastKnown)), 'Last known location');
  });

  test('no selection asks for one', () {
    expect(ScaffoldWithNavBar.locationLabel(null), 'Choose a location');
  });
  testWidgets(
      'when a place is needed the failure is the dialog, not text over the page',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const Failure failure = TimeoutFailure('No fix');
    final GoRouter router = GoRouter(initialLocation: '/a', routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
          builder: (BuildContext context, GoRouterState state,
                  StatefulNavigationShell shell) =>
              ScaffoldWithNavBar(navigationShell: shell),
          branches: <StatefulShellBranch>[
            for (final String path in <String>['/a', '/b', '/c', '/d'])
              StatefulShellBranch(routes: <RouteBase>[
                GoRoute(
                    path: path,
                    builder: (BuildContext context, GoRouterState state) =>
                        Text('Page $path')),
              ]),
          ]),
    ]);
    addTearDown(router.dispose);
    final ProviderContainer container =
        ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(_Pending.new),
      observerAcquisitionProvider.overrideWith((Ref ref) =>
          const ObserverAcquisitionState(
              phase: ObserverAcquisitionPhase.fallbackChoiceRequired,
              attemptOrigin: LocationAttemptOrigin.automatic,
              generation: 2,
              failure: failure)),
      lastLocationStoreProvider.overrideWithValue(_NoLast()),
      gpsReminderStoreProvider.overrideWithValue(_GpsStore()),
      globalLoadingProvider.overrideWithValue(false),
      userLocationsNotifierProvider
          .overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    final String title = locationRecoveryTitle(failure);
    expect(find.text(title), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AstrDialog), matching: find.text(title)),
        findsOneWidget,
        reason: 'The failure lives only in the dialog');
    expect(find.byType(AstrStatus), findsNothing,
        reason: 'No inline status, spinner or button over the page');
    expect(find.text(locationRecoveryDetail(failure)), findsOneWidget);
    expect(find.text('Choose location'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
