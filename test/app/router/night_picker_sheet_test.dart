import 'package:astr/app/router/night_picker_sheet.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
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
      const Right<Failure, GeoLocation>(GeoLocation(latitude: 51.5, longitude: -0.12, name: 'London'));
}

class _Store implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

void main() {
  final DateTime today = DateTime(2026, 10, 12, 20);
  Widget host(ValueChanged<DateTime> select) => MaterialApp(theme: AstrTheme.dark,
    home: Scaffold(body: NightPickerSheet(selected: today, first: today.subtract(const Duration(days: 10)),
      last: today.add(const Duration(days: 10)), today: today, onSelect: select, closeIcon: Icons.close)));

  testWidgets('21 ordered nights with exactly one selected and named adjacent dates', (WidgetTester tester) async {
    await tester.pumpWidget(host((DateTime _) {}));
    final AstrSheet sheet = tester.widget<AstrSheet>(find.byType(AstrSheet));
    expect(sheet.title, 'Choose a night');
    expect(sheet.subtitle, 'Cloud cover forecasts reach 10 days either side of today');
    final List<AstrListRow> rows = sheet.children.cast<AstrListRow>();
    expect(rows, hasLength(21));
    expect(rows.first.subtitle, '2 Oct');
    expect(rows.last.subtitle, '22 Oct');
    expect(rows.where((AstrListRow row) => row.selected), hasLength(1));
    expect(rows.singleWhere((AstrListRow row) => row.selected).title, 'Today');
    expect(rows[9].title, 'Yesterday');
    expect(rows[11].title, 'Tomorrow');
    expect(rows[13].title, 'Thursday');
  });

  testWidgets('a tapped night reports the evening instant of that date', (WidgetTester tester) async {
    final List<DateTime> selected = <DateTime>[];
    await tester.pumpWidget(host(selected.add));
    expect(find.text('2 Oct'), findsOneWidget);
    await tester.tap(find.text('2 Oct'));
    expect(selected, <DateTime>[DateTime(2026, 10, 2, 22)]);
    expect(selected.single.hour, kObservingNightHour);
  });

  testWidgets('rows either side of today select the night they name', (WidgetTester tester) async {
    tz.initializeTimeZones();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      locationServiceProvider.overrideWithValue(_LondonFix()),
      lastLocationStoreProvider.overrideWithValue(_Store()),
      observerClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 12, 8)),
    ]);
    await container.read(astrContextProvider.future);
    final List<DateTime> emitted = <DateTime>[];
    await tester.pumpWidget(host(emitted.add));
    // Before today, today and after today; each emitted value goes to a real notifier.
    for (final (String text, DateTime night) in <(String, DateTime)>[
      ('2 Oct', DateTime.utc(2026, 10, 2)),
      ('11 Oct', DateTime.utc(2026, 10, 11)),
      ('12 Oct', DateTime.utc(2026, 10, 12)),
      ('13 Oct', DateTime.utc(2026, 10, 13)),
      ('22 Oct', DateTime.utc(2026, 10, 22)),
    ]) {
      emitted.clear();
      // The sheet builds its rows lazily, so press the row the sheet holds.
      final List<AstrListRow> sheetRows =
          tester.widget<AstrSheet>(find.byType(AstrSheet)).children.cast<AstrListRow>();
      sheetRows.singleWhere((AstrListRow row) => row.subtitle == text).onPressed!();
      expect(emitted, hasLength(1));
      container.read(astrContextProvider.notifier).updateDate(emitted.single);
      expect(observingFrameDate(container.read(astrContextProvider).requireValue), night, reason: text);
    }
    // The notifier's minute timer must be gone before the test ends.
    container.dispose();
  });

  testWidgets('the highlighted row follows the selected night, including the night in progress before noon',
      (WidgetTester tester) async {
    Widget hostSelected(DateTime selected) => MaterialApp(theme: AstrTheme.dark,
        home: Scaffold(body: NightPickerSheet(selected: selected, first: today.subtract(const Duration(days: 10)),
            last: today.add(const Duration(days: 10)), today: today, onSelect: (DateTime _) {}, closeIcon: Icons.close)));
    String highlighted() => tester.widget<AstrSheet>(find.byType(AstrSheet)).children.cast<AstrListRow>()
        .singleWhere((AstrListRow row) => row.selected).subtitle!;

    await tester.pumpWidget(hostSelected(DateTime.utc(2026, 10, 15)));
    expect(highlighted(), '15 Oct');
    // 08:00 on 12 Oct: the night in progress began on the evening of 11 Oct.
    await tester.pumpWidget(hostSelected(observingFrameOf(DateTime(2026, 10, 12, 8))));
    expect(highlighted(), '11 Oct');
  });
}
