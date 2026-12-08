import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/global_loading_provider.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/context/data/gps_reminder_store.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/gps_reminder_provider.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

// Real-font widget captures for plan 10-05: the real shell with its
// GpsRecoveryHost presenting the shared GPS-off dialog over the location
// recovery. Evidence only: not a live-device or physical Red Mode review.
class Store implements GpsReminderStore {
  @override
  Future<GpsReminderSuppression?> read() async => null;
  @override
  Future<void> write(GpsReminderSuppression value) async {}
}

class NoLast implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

class Pending extends AstrContextNotifier {
  @override
  Future<AstrContext> build() => Completer<AstrContext>().future;
}

class Places extends UserLocationsNotifier {
  @override
  Future<List<UserLocation>> build() async => <UserLocation>[];
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final RenderRepaintBoundary boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/10-05-flutter-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  }).timeout(const Duration(seconds: 30));
}

void main() {
  setUpAll(() async {
    for (final MapEntry<String, String> entry in <String, String>{
      'Satoshi': 'assets/fonts/Satoshi-Medium.ttf',
      'Inter': 'assets/fonts/Inter-Regular.ttf',
    }.entries) {
      final FontLoader loader = FontLoader(entry.key)
        ..addFont(rootBundle.load(entry.value));
      await loader.load();
    }
    final FontLoader bold = FontLoader('Satoshi')
      ..addFont(rootBundle.load('assets/fonts/Satoshi-Bold.ttf'));
    await bold.load();
  });
  for (final (String name, Size size, double scale, bool red) s
      in <(String, Size, double, bool)>[
    ('shell-gps-desktop', const Size(1200, 900), 1, false),
    ('shell-gps-narrow', const Size(390, 844), 1, false),
    ('shell-gps-text200-short', const Size(390, 600), 2, false),
    ('shell-gps-narrow-red', const Size(390, 844), 1, true),
  ]) {
    testWidgets('capture ${s.$1}', (WidgetTester tester) async {
      tester.view.physicalSize = s.$2;
      tester.view.devicePixelRatio = 1;
      final GlobalKey key = GlobalKey();
      final GoRouter router =
          GoRouter(initialLocation: '/a', routes: <RouteBase>[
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
                          const SizedBox.shrink()),
                ]),
            ]),
      ]);
      final ProviderContainer container =
          ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(Pending.new),
        observerAcquisitionProvider.overrideWithValue(
            const ObserverAcquisitionState(
                phase: ObserverAcquisitionPhase.fallbackChoiceRequired,
                attemptOrigin: LocationAttemptOrigin.automatic,
                generation: 1,
                failure: LocationServicesDisabledFailure())),
        gpsReminderStoreProvider.overrideWithValue(Store()),
        locationServicesEnabledProvider.overrideWithValue(() async => false),
        lastLocationStoreProvider.overrideWithValue(NoLast()),
        globalLoadingProvider.overrideWithValue(false),
        userLocationsNotifierProvider.overrideWith(Places.new),
      ]);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
              key: key,
              child: MaterialApp.router(
                  theme: AstrTheme.dark,
                  debugShowCheckedModeBanner: false,
                  routerConfig: router,
                  builder: (BuildContext context, Widget? child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                          textScaler: TextScaler.linear(s.$3),
                          disableAnimations: true),
                      child: RedModeOverlay(enabled: s.$4, child: child!))))));
      await tester.pumpAndSettle();
      expect(find.text('Understood'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (s.$3 == 2) {
        await tester.ensureVisible(find.text('Understood'));
        await tester.pumpAndSettle();
      }
      await capture(tester, key, s.$1);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      router.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
