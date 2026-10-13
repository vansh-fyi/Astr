import 'dart:async';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy, place;

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this.future);
  final Future<AstrContext> future;
  @override
  Future<AstrContext> build() => future;
}

void main() {
  Future<void> pump(WidgetTester tester, Future<AstrContext> observer) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      astrContextProvider.overrideWith(() => FixedObserver(observer)),
      userLocationsNotifierProvider
          .overrideWith(() => LocationsSpy(locations: <UserLocation>[place])),
    ], child: const MaterialApp(home: Scaffold(body: LocationSheet()))));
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
    pending.completeError(LocationSelectionRequired(const LocationFailure('denied'), LastLocation(const GeoLocation(latitude: 4, longitude: 5), DateTime.now().toUtc())));
    await tester.pump();
    await tester.pump();
    expect(find.text('Current location unavailable'), findsOneWidget);
    expect(find.text('Use last-known location'), findsOneWidget);
    expect(find.textContaining('Last-known location ·'), findsOneWidget);
    expect(find.text('Selected'), findsNothing);
  });
}
