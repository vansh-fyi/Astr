import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import '../../../test/features/context/presentation/widgets/location_sheet_test.dart' show FixedObserver, EmptyLastLocationStore;
import '../../../test/features/profile/presentation/widgets/location_options_sheet_test.dart' show LocationsSpy;

void main() {
  setUpAll(() async {
    for (final entry in <String, String>{'Satoshi': 'assets/fonts/Satoshi-Medium.ttf',
      'Inter': 'assets/fonts/Inter-Regular.ttf', 'packages/ionicons/Ionicons': 'packages/ionicons/assets/fonts/Ionicons.ttf'}.entries) {
      final FontLoader loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
      await loader.load();
    }
  });
  for (final (String name, double width, double scale, Failure cause, LastLocation? stored) scenario in <(String, double, double, Failure, LastLocation?)>[
    ('desktop-denied', 1200, 1, const PermissionFailure('Denied'), const LastLocation(GeoLocation(latitude: 4, longitude: 5, name: 'Previous observing place'), null)),
    ('narrow-timeout', 390, 1, const TimeoutFailure('No fix'), null),
    ('narrow-red-timeout', 390, 1, const TimeoutFailure('No fix'), null),
    ('text200-disabled', 390, 2, const LocationServicesDisabledFailure(), const LastLocation(GeoLocation(latitude: 4, longitude: 5, name: 'A very long last-known observing place beside the northern mountain ridge'), null)),
  ]) {
    testWidgets('capture ${scenario.$1}', (WidgetTester tester) async {
      tester.view.physicalSize = Size(scenario.$2, 1600);
      tester.view.devicePixelRatio = 1;
      final Completer<AstrContext> observer = Completer<AstrContext>();
      final GlobalKey capture = GlobalKey();
      await tester.pumpWidget(ProviderScope(overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedObserver(observer.future)),
        lastLocationStoreProvider.overrideWithValue(EmptyLastLocationStore()),
        observerClockProvider.overrideWithValue(() => DateTime.utc(2026, 11, 1)),
        userLocationsNotifierProvider.overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
      ], child: RepaintBoundary(key: capture, child: MaterialApp(theme: AstrTheme.dark, debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scenario.$3), disableAnimations: true), child: child!),
        home: RedModeOverlay(enabled: scenario.$1.contains('red'), child: const Scaffold(body: LocationSheet()))))));
      await tester.pump();
      observer.completeError(LocationSelectionRequired(scenario.$4, scenario.$5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (scenario.$3 == 2) {
        await tester.ensureVisible(find.text('Use last-known location'));
        await tester.pumpAndSettle();
      }
      final RenderRepaintBoundary boundary = capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('/tmp/10-02-final-${scenario.$1}.png').writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
