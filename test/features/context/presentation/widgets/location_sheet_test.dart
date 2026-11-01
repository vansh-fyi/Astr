import 'dart:async';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy, place;

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this._result);
  final Future<AstrContext> _result;
  @override
  Future<AstrContext> build() => _result;
}

class EmptyLastLocationStore implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

void main() {
  Future<void> pump(WidgetTester tester, Future<AstrContext> observer,
      {double width = 1200, double textScale = 1}) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(observer)),
          lastLocationStoreProvider.overrideWithValue(EmptyLastLocationStore()),
          userLocationsNotifierProvider.overrideWith(
              () => LocationsSpy(locations: <UserLocation>[place])),
        ],
        child: MaterialApp(
            builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!),
            home: const Scaffold(body: LocationSheet()))));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('saved selection has words and current row remains unselected',
      (WidgetTester tester) async {
    await pump(
        tester,
        Future<AstrContext>.value(AstrContext(
            selectedDate: DateTime(2025),
            location: const GeoLocation(latitude: 1, longitude: 2),
            origin: SelectionOrigin.manual)));
    expect(find.text('Selected'), findsOneWidget);
    expect(find.text('Stale'), findsOneWidget);
    expect(find.text('Add location manually'), findsOneWidget);
  });
  testWidgets('acquiring shows the shared spinner',
      (WidgetTester tester) async {
    final Completer<AstrContext> pending = Completer<AstrContext>();
    await pump(tester, pending.future);
    expect(find.byType(AstrSpinner), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('denied fix offers explicit last-known with age',
      (WidgetTester tester) async {
    final Completer<AstrContext> pending = Completer<AstrContext>();
    await pump(tester, pending.future);
    pending.completeError(LocationSelectionRequired(
        const LocationFailure('denied'),
        LastLocation(const GeoLocation(latitude: 4, longitude: 5),
            DateTime.now().toUtc())));
    await tester.pump();
    await tester.pump();
    expect(find.text('Current location unavailable'), findsOneWidget);
    expect(find.text('Use last-known location'), findsOneWidget);
    expect(find.textContaining('Recorded'), findsOneWidget);
    expect(find.text('Selected'), findsNothing);
  });

  for (final (Failure failure, String title) in <(Failure, String)>[
    (const LocationServicesDisabledFailure(), 'Location services are off'),
    (const PermissionFailure('Denied'), 'Location access is off for Astr'),
    (const TimeoutFailure('No fix'), 'Couldn’t find your location'),
    (const LocationFailure('Offline provider'), 'Current location unavailable'),
  ]) {
    testWidgets('local recovery preserves cause: $title',
        (WidgetTester tester) async {
      final Completer<AstrContext> pending = Completer<AstrContext>();
      await pump(tester, pending.future);
      pending.completeError(LocationSelectionRequired(failure, null));
      await tester.pump();
      await tester.pump();
      expect(find.text(title), findsOneWidget);
      expect(find.text('Choose location'), findsOneWidget);
      expect(find.text('Use last-known location'), findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'long last-known identity and unknown age remain complete at 200 percent',
      (WidgetTester tester) async {
    const String name =
        'A very long last-known observing place beside the northern mountain ridge';
    final Completer<AstrContext> pending = Completer<AstrContext>();
    await pump(tester, pending.future, width: 390, textScale: 2);
    pending.completeError(const LocationSelectionRequired(
        PermissionFailure('Denied'),
        LastLocation(
            GeoLocation(latitude: 4, longitude: 5, name: name), null)));
    await tester.pump();
    await tester.pump();
    final Text identity = tester.widget<Text>(find.text('$name\nAge unknown'));
    expect(identity.maxLines, isNull);
    expect(identity.overflow, isNull);
    expect(find.text('Use last-known location'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'manual search is reachable while current location is still acquiring',
      (WidgetTester tester) async {
    final Completer<AstrContext> pending = Completer<AstrContext>();
    final GoRouter router = GoRouter(routes: <RouteBase>[
      GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) => Scaffold(
              body: TextButton(
                  onPressed: () => showAstrSheet<void>(
                      context: context, builder: (_) => const LocationSheet()),
                  child: const Text('Open location')))),
      GoRoute(
          path: '/settings/locations/add',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: Text('Manual search'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      astrContextProvider.overrideWith(() => FixedObserver(pending.future)),
      lastLocationStoreProvider.overrideWithValue(EmptyLastLocationStore()),
      userLocationsNotifierProvider
          .overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
    ], child: MaterialApp.router(routerConfig: router)));
    await tester.tap(find.text('Open location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Choose location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Manual search'), findsOneWidget);
    expect(pending.isCompleted, isFalse);
  });
}
