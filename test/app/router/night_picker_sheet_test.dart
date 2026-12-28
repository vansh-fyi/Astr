import 'package:astr/app/router/night_picker_sheet.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observing_night_date.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz;

class _LondonFix implements ILocationService {
  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() async =>
      const Right<Failure, GeoLocation>(
          GeoLocation(latitude: 51.5, longitude: -0.12, name: 'London'));
}

class _Store implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

void main() {
  final DateTime today = DateTime(2026, 10, 12, 20);
  Widget host(ValueChanged<DateTime> select,
      {DateTime? selected, DateTime? reference}) {
    final DateTime current = reference ?? today;
    final ({DateTime first, DateTime last}) bounds =
        observingNightBounds(current);
    return MaterialApp(
      theme: AstrTheme.dark,
      home: Scaffold(
        body: NightPickerSheet(
          selected: selected ?? current,
          first: bounds.first,
          last: bounds.last,
          today: current,
          onSelect: select,
          closeIcon: Icons.close,
        ),
      ),
    );
  }

  Finder day(String number) => find.widgetWithText(AstrGlassButton, number);

  Finder monthArrow(String label) => find.byWidgetPredicate(
      (Widget widget) => widget is AstrGlassTile && widget.label == label);

  testWidgets(
      'the calendar grids the month and enables only the 21 permitted dates',
      (WidgetTester tester) async {
    final List<DateTime> selected = <DateTime>[];
    await tester.pumpWidget(host(selected.add));
    final AstrSheet sheet = tester.widget<AstrSheet>(find.byType(AstrSheet));
    expect(sheet.title, 'Choose a night');
    expect(sheet.subtitle, '10 days either side of today');
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('Sun'), findsOneWidget);
    expect(find.byType(AstrGlassButton), findsNWidgets(21));
    expect(tester.widget<AstrGlassButton>(day('12')).semanticLabel,
        'Today, Monday, October 12, 2026');
    expect(tester.widget<AstrGlassButton>(day('12')).selected, isTrue);
    expect(day('1'), findsNothing);
    expect(day('23'), findsNothing);
    await tester.tap(find.text('23'));
    expect(selected, isEmpty);
    expect(tester.widget<AstrGlassTile>(monthArrow('Previous month')).onPressed,
        isNull);
    expect(tester.widget<AstrGlassTile>(monthArrow('Next month')).onPressed,
        isNull);
  });

  testWidgets(
      'today plus 10 and minus 10 are selectable; plus 11 and minus 11 are disabled',
      (WidgetTester tester) async {
    final List<DateTime> selected = <DateTime>[];
    // Oct 12 plus 10 is Oct 22 and minus 10 is Oct 2, all in one month grid.
    await tester.pumpWidget(host(selected.add));
    final NightPickerSheet sheet =
        tester.widget<NightPickerSheet>(find.byType(NightPickerSheet));
    expect(sheet.first, observingNightBounds(today).first);
    expect(sheet.last, observingNightBounds(today).last);
    expect(sheet.first, DateTime(2026, 10, 2));
    expect(sheet.last, DateTime(2026, 10, 22));
    await tester.ensureVisible(day('22'));
    await tester.tap(day('22'));
    expect(selected, <DateTime>[DateTime(2026, 10, 22, kObservingNightHour)]);
    selected.clear();
    await tester.ensureVisible(day('2'));
    await tester.tap(day('2'));
    expect(selected, <DateTime>[DateTime(2026, 10, 2, kObservingNightHour)]);
    selected.clear();
    expect(day('23'), findsNothing, reason: 'plus 11 has no enabled button');
    expect(day('1'), findsNothing, reason: 'minus 11 has no enabled button');
    await tester.tap(find.text('23'));
    await tester.tap(find.text('1'));
    expect(selected, isEmpty);
  });

  testWidgets(
      'month navigation crosses the year boundary and selects the evening',
      (WidgetTester tester) async {
    final List<DateTime> selected = <DateTime>[];
    await tester
        .pumpWidget(host(selected.add, reference: DateTime(2026, 12, 28)));
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(monthArrow('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(tester.widget<AstrGlassTile>(monthArrow('Next month')).onPressed,
        isNull);
    expect(day('8'), findsNothing);
    await tester.ensureVisible(day('7'));
    await tester.tap(day('7'));
    expect(selected, <DateTime>[DateTime(2027, 1, 7, kObservingNightHour)]);
    await tester.tap(monthArrow('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
  });

  for (final double width in <double>[360, 384]) {
    testWidgets('all seven date columns fit at ${width.toInt()} logical pixels',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(Size(width, 832));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final List<DateTime> selected = <DateTime>[];
      await tester
          .pumpWidget(host(selected.add, reference: DateTime(2026, 12, 8)));
      final Finder horizontal = find.byWidgetPredicate((Widget widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right);
      expect(tester.state<ScrollableState>(horizontal).position.maxScrollExtent,
          0);
      expect(find.byType(Scrollbar), findsNothing);
      final Finder saturday = day('12');
      final Finder target =
          find.ancestor(of: saturday, matching: find.byType(AstrHitTarget));
      final Size targetSize = tester.getSize(target);
      expect(targetSize.width, closeTo(width / 7, 0.001));
      expect(targetSize.height, 55);
      await tester.tap(saturday);
      expect(selected, <DateTime>[DateTime(2026, 12, 12, kObservingNightHour)]);
    });
  }

  testWidgets(
      'a narrow sheet can scroll to Saturday without shrinking its hit target',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final List<DateTime> selected = <DateTime>[];
    await tester.pumpWidget(host(selected.add));
    final Finder saturday = day('3');
    final Finder target =
        find.ancestor(of: saturday, matching: find.byType(AstrHitTarget));
    expect(tester.getSize(target), const Size(55, 55));
    await tester.drag(find.text('Wed'), const Offset(-80, 0));
    await tester.pumpAndSettle();
    await tester.tap(saturday);
    expect(selected, <DateTime>[DateTime(2026, 10, 3, kObservingNightHour)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dates either side of today select the night they name',
      (WidgetTester tester) async {
    tz.initializeTimeZones();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      locationServiceProvider.overrideWithValue(_LondonFix()),
      lastLocationStoreProvider.overrideWithValue(_Store()),
      observerClockProvider
          .overrideWithValue(() => DateTime.utc(2026, 10, 12, 8)),
    ]);
    await container.read(astrContextProvider.future);
    final List<DateTime> emitted = <DateTime>[];
    await tester.pumpWidget(host(emitted.add));
    // Before today, today and after today; each emitted value goes to a real notifier.
    for (final (String text, DateTime night) in <(String, DateTime)>[
      ('2', DateTime.utc(2026, 10, 2)),
      ('11', DateTime.utc(2026, 10, 11)),
      ('12', DateTime.utc(2026, 10, 12)),
      ('13', DateTime.utc(2026, 10, 13)),
      ('22', DateTime.utc(2026, 10, 22)),
    ]) {
      emitted.clear();
      await tester.ensureVisible(day(text));
      await tester.tap(day(text));
      expect(emitted, hasLength(1));
      container.read(astrContextProvider.notifier).updateDate(emitted.single);
      expect(
          observingFrameDate(container.read(astrContextProvider).requireValue),
          night,
          reason: text);
    }
    // The notifier's minute timer must be gone before the test ends.
    container.dispose();
  });

  testWidgets('the calendar opens on the named night before local noon',
      (WidgetTester tester) async {
    final DateTime morning = DateTime(2026, 11, 1, 8);
    await tester.pumpWidget(host(
      (_) {},
      reference: morning,
      selected: observingFrameOf(morning),
    ));
    expect(find.text('October 2026'), findsOneWidget);
    expect(tester.widget<AstrGlassButton>(day('31')).selected, isTrue);
  });
}
