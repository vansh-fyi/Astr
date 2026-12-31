// The Forecast day row (website/content/components/forecast-day-row.mdx, D-04
// to D-06, OPEN-2). One observing night as a list row: the weekday or Today, the
// date and the cloud value or --:--, and at the end the sky
// state over the bars it fills with at most one short pill. A night with weather coverage is a pressable
// row; a night without it is a static row at full strength that can never select
// a night. The row draws only what it is given, shows every line at 200 percent
// text and at 320 logical pixels, and keeps its trailing column at or under f144.
import 'package:astr/core/design/astr_forecast.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {double width = 377, double scale = 1}) => MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(child: SizedBox(width: width, child: child)),
        ),
      ),
    );

final Finder _row = find.byType(AstrListRow);
final Finder _trailing = find.byWidgetPredicate(
  (Widget w) => w is ConstrainedBox && w.constraints.maxWidth == AstrSpace.f144,
);

/// Every semantics node in the tree that is a button.
List<SemanticsNode> _buttons(WidgetTester tester) {
  final List<SemanticsNode> found = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.getSemanticsData().flagsCollection.isButton) found.add(node);
    node.visitChildren((SemanticsNode child) {
      walk(child);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(Scaffold)));
  return found;
}

Widget _covered({VoidCallback? onPressed, bool selected = false}) => AstrForecastDayRow(
      title: 'Tuesday',
      date: '29 Dec',
      state: 'Starry skies',
      bars: 4,
      cloud: 'Cloud 32%',
      selected: selected,
      onPressed: onPressed ?? () {},
    );

const Widget _beyond = AstrForecastDayRow(
  title: 'Saturday',
  date: '9 Jan',
  state: 'Starry skies',
  note: 'Weather unavailable',
);

void main() {
  group('covered night', () {
    testWidgets('shows the title, the date, the cloud and the state over its bars', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_covered()));

      expect(find.text('Tuesday, 29 Dec'), findsOneWidget);
      expect(tester.widget<AstrListRow>(_row).subtitle, 'Cloud 32%');
      expect(find.text('Starry skies'), findsOneWidget);
      expect(tester.widget<AstrRatingBars>(find.byType(AstrRatingBars)).lit, 4);
      expect(find.textContaining('--:--'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('the state is on the line of the title', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_covered()));

      expect(tester.getRect(find.text('Starry skies')).top, tester.getRect(find.text('Tuesday, 29 Dec')).top);
    });

    testWidgets('is one button and reports each press once', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int presses = 0;
      await tester.pumpWidget(_host(_covered(onPressed: () => presses++)));

      expect(_buttons(tester), hasLength(1));
      await tester.tap(_row);
      await tester.pump();
      expect(presses, 1);
      semantics.dispose();
    });

    testWidgets('a selected row reports the selected state and adds no words', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_covered(selected: true)));

      expect(tester.widget<AstrListRow>(_row).selected, isTrue);
      expect(tester.widget<AstrListRow>(_row).selectedLabel, isNull);
      expect(tester.getSemantics(_row), containsSemantics(isSelected: true));
      expect(find.byType(AstrPill), findsNothing);
      semantics.dispose();
    });

    testWidgets('a covered night that also needs a pill shows the value and one pill', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrForecastDayRow(
        title: 'Tuesday',
        date: '29 Dec',
        state: 'Starry skies',
        cloud: 'Cloud 32%',
        note: 'Date not supported',
      )));

      expect(find.textContaining('Cloud 32%'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
    });
  });

  group('night beyond weather coverage', () {
    testWidgets('shows the state, --:-- and exactly one pill', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_beyond));

      expect(tester.widget<AstrListRow>(_row).subtitle, '--:--');
      expect(find.text('Starry skies'), findsOneWidget);
      expect(find.byType(AstrRatingBars), findsNothing, reason: 'no bars for half an answer');
      expect(find.text('Weather unavailable'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);
      // The row draws no cloud value it was not given.
      expect(find.textContaining('Cloud'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('is not a button and has no press callback', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_beyond));

      expect(_buttons(tester), isEmpty);
      expect(tester.widget<AstrListRow>(_row).onPressed, isNull);
      expect(tester.widget<AstrListRow>(_row).onLongPress, isNull);
      semantics.dispose();
    });

    testWidgets('a row with no callback offers no tap or long-press action and ignores touches', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_beyond));
      await tester.tap(_row);
      await tester.longPress(_row);
      await tester.pump();

      expect(tester.takeException(), isNull);
      final SemanticsData data = tester.getSemantics(_row).getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.hasAction(SemanticsAction.longPress), isFalse);
      semantics.dispose();
    });

    testWidgets('is drawn at full strength, not as a dimmed disabled row', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_beyond));

      expect(tester.widget<AstrListRow>(_row).enabled, isTrue);
      final Iterable<Opacity> dimmed =
          tester.widgetList<Opacity>(find.byType(Opacity)).where((Opacity o) => o.opacity == Mag.m2);
      expect(dimmed, isEmpty);
    });

    testWidgets('--:-- is heard as Unavailable', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_beyond));

      // The row's one name carries the word, not the dashes.
      expect(tester.getSemantics(_row).label, allOf(contains('Unavailable'), isNot(contains('--:--'))));
      semantics.dispose();
    });
  });

  group('other states', () {
    testWidgets('weather failed keeps the state with its one pill, static', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrForecastDayRow(
        title: 'Friday',
        date: '1 Jan',
        state: 'Few stars',
        note: 'Weather unavailable for this time',
      )));

      expect(tester.widget<AstrListRow>(_row).subtitle, '--:--');
      expect(find.text('Weather unavailable for this time'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
      expect(tester.widget<AstrListRow>(_row).onPressed, isNull);
    });

    testWidgets('a date that is not supported shows the date alone and its one pill', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrForecastDayRow(
        title: 'Monday',
        date: '28 Dec 2027',
        note: 'Date not supported',
      )));

      expect(tester.widget<AstrListRow>(_row).subtitle, '--:--');
      expect(find.text('Date not supported'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
    });

    testWidgets('a night with no darkness shows its words', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrForecastDayRow(
        title: 'Sunday',
        date: '21 Jun',
        state: 'The sky does not get dark enough',
        cloud: 'Cloud 12%',
      )));

      expect(tester.widget<AstrListRow>(_row).subtitle, 'Cloud 12%');
      expect(find.text('The sky does not get dark enough'), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('loading shows the title, the date and the spinner and no values', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrForecastDayRow(title: 'Wednesday', date: '30 Dec', loading: true)));

      expect(find.text('Wednesday, 30 Dec'), findsOneWidget);
      expect(tester.widget<AstrListRow>(_row).subtitle, isNull);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      expect(find.textContaining('Cloud'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a loading row is static even when it is given a callback', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrForecastDayRow(
        title: 'Wednesday',
        date: '30 Dec',
        loading: true,
        onPressed: () {},
      )));

      expect(tester.widget<AstrListRow>(_row).onPressed, isNull);
      expect(_buttons(tester), isEmpty);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  });

  group('what the row refuses', () {
    test('a loading row takes no state, cloud value or note', () {
      expect(() => AstrForecastDayRow(title: 't', date: 'd', loading: true, state: 'Starry skies'), throwsAssertionError);
      expect(() => AstrForecastDayRow(title: 't', date: 'd', loading: true, cloud: 'Cloud 1%'), throwsAssertionError);
      expect(() => AstrForecastDayRow(title: 't', date: 'd', loading: true, note: 'Weather unavailable'), throwsAssertionError);
    });

    test('bars need a state and stay within 0 to 5', () {
      expect(() => AstrForecastDayRow(title: 't', date: 'd', cloud: 'Cloud 1%', bars: 3), throwsAssertionError);
      expect(() => AstrForecastDayRow(title: 't', date: 'd', state: 's', cloud: 'Cloud 1%', bars: 6), throwsAssertionError);
    });

    test('--:-- needs its one pill', () {
      expect(() => AstrForecastDayRow(title: 't', date: 'd', state: 'Starry skies'), throwsAssertionError);
    });

  });

  group('long text and narrow width', () {
    const AstrForecastDayRow longest = AstrForecastDayRow(
      title: 'Wednesday',
      date: '30 Dec',
      state: 'Milky Way visible',
      note: 'Weather unavailable for this time',
    );

    for (final double scale in <double>[1, 2]) {
      for (final double width in <double>[320, 377]) {
        testWidgets('shows every line with no overflow at $width wide and $scale text', (WidgetTester tester) async {
          await tester.pumpWidget(_host(longest, width: width, scale: scale));

          expect(tester.takeException(), isNull);
          expect(find.text('Wednesday, 30 Dec'), findsOneWidget);
          expect(tester.widget<AstrListRow>(_row).subtitle, '--:--');
          expect(find.text('Milky Way visible'), findsOneWidget);
          expect(find.text('Weather unavailable for this time'), findsOneWidget);
          expect(tester.widget<AstrListRow>(_row).titleMaxLines, isNull);
          expect(tester.widget<AstrListRow>(_row).subtitleMaxLines, isNull);
          // The trailing column never passes f144.
          expect(tester.getSize(_trailing.first).width, lessThanOrEqualTo(AstrSpace.f144));
          // The row stays inside its width.
          expect(tester.getSize(_row).width, lessThanOrEqualTo(width));
        });
      }
    }

    testWidgets('the row grows taller at 200 percent text', (WidgetTester tester) async {
      await tester.pumpWidget(_host(longest, width: 320));
      final double normal = tester.getSize(_row).height;
      await tester.pumpWidget(_host(longest, width: 320, scale: 2));

      expect(tester.takeException(), isNull);
      expect(tester.getSize(_row).height, greaterThan(normal));
    });

    testWidgets('a covered row at 320 wide and 200 percent text does not overflow', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_covered(), width: 320, scale: 2));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Cloud 32%'), findsOneWidget);
      expect(find.byType(AstrRatingBars), findsOneWidget);
    });
  });
}
