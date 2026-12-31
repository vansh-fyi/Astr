// The events section (website/content/components/event-list.mdx, D-06, D-14,
// D-17). The section header, the event rows under it, one card per date, and six
// states that never share words: loading, events, empty, failure, unsupported
// and no night. The tests check each state, that a date is drawn and heard once,
// that rows are never drawn outside the states that allow them (an outage is
// never a quiet night), and that narrow widths and large text never overflow.
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

Widget _host(Widget child, {double width = AstrLayout.w377, double scale = 1}) => MaterialApp(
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

const String _longName =
    'Moon and Venus close approach, low in the south-west with the Moon below the horizon for most of the night';

Widget _rateable(String name, {String? note, VoidCallback? onMap}) => AstrEventRow(
      name: name,
      glyph: TablerIcons.moon,
      visibility: AstrRowVisibility('Good', window: 'from 21:40', note: note),
      onShowOnMap: onMap,
    );

AstrEventGroup _thursday({String? note, bool withNote = false}) => AstrEventGroup(
      label: 'Thursday 14 January',
      rows: <Widget>[
        _rateable('Moon and Jupiter conjunction', note: withNote ? 'Clouds not included' : null, onMap: () {}),
        const AstrEventRow(name: 'Full Moon', glyph: TablerIcons.moon, time: '03:08'),
      ],
      note: note,
    );

const AstrEventGroup _friday = AstrEventGroup(
  label: 'Friday 15 January',
  rows: <Widget>[AstrEventRow(name: 'Last quarter Moon', glyph: TablerIcons.moon, time: '09:05')],
);

AstrEventList _upcoming({
  AstrEventListState state = AstrEventListState.events,
  List<AstrEventGroup>? groups,
  String? caption,
  VoidCallback? onRetry,
}) =>
    AstrEventList(
      title: 'Upcoming events',
      state: state,
      groups: groups ?? <AstrEventGroup>[_thursday(), _friday],
      caption: caption,
      onRetry: onRetry,
    );

AstrEventList _today(AstrEventListState state, {String? caption, VoidCallback? onRetry, List<AstrEventGroup> groups = const <AstrEventGroup>[]}) =>
    AstrEventList(title: 'Events of today', state: state, caption: caption, onRetry: onRetry, groups: groups);

final Finder _rows = find.byType(AstrEventRow);
final Finder _spinner = find.byType(AstrSpinner);
final Finder _pill = find.byType(AstrPill);
final Finder _retry = find.byWidgetPredicate((Widget w) => w is AstrGlassTile && !w.decorative && w.label == 'Retry');

/// What the section's card takes from its width: padding and hairline, both sides.
const double _card = (AstrSpace.f13 + AstrSpace.f1) * 2;

void main() {
  group('loading', () {
    testWidgets('is the header with a spinner and no rows, no caption and no pill', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.loading)));

      expect(find.text('Events of today'), findsOneWidget);
      expect(_spinner, findsOneWidget);
      expect(_rows, findsNothing);
      expect(_pill, findsNothing);
    });

    testWidgets('never draws the spinner in any other state', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming()));
      expect(_spinner, findsNothing);
    });

    testWidgets('refuses rows, so a new place or night never shows the previous ones', (WidgetTester tester) async {
      await tester.pumpWidget(_host(
        const AstrEventList(title: 'Events of today', state: AstrEventListState.loading, groups: <AstrEventGroup>[_friday]),
      ));

      expect(tester.takeException(), isAssertionError);
    });
  });

  group('events and the date column', () {
    testWidgets('each date is one card, the date over its rows, inside the one section card', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming()));

      expect(find.text('Thursday 14 January'), findsOneWidget);
      expect(find.text('Friday 15 January'), findsOneWidget);
      expect(_rows, findsNWidgets(3));
      expect(find.byType(AstrGlassCard), findsNWidgets(3));

      final Rect thursday = tester.getRect(find.byType(AstrGlassCard).at(1));
      final Rect friday = tester.getRect(find.byType(AstrGlassCard).last);
      expect(thursday.width, AstrLayout.w377 - _card);
      expect(friday.top - thursday.bottom, AstrSpace.f13);
      final Rect date = tester.getRect(find.text('Thursday 14 January'));
      expect(date.center.dx, moreOrLessEquals(thursday.center.dx, epsilon: 0.5));
      expect(date.bottom, lessThan(tester.getRect(_rows.first).top));
      expect(tester.getRect(_rows.at(1)).top - tester.getRect(_rows.first).bottom, AstrSpace.f8);
    });

    testWidgets('one event reads the same as many', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: <AstrEventGroup>[_friday])));

      expect(find.text('Friday 15 January'), findsOneWidget);
      expect(_rows, findsOneWidget);
    });

    testWidgets('groups keep the order given', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming()));

      expect(tester.getTopLeft(find.text('Thursday 14 January')).dy, lessThan(tester.getTopLeft(find.text('Friday 15 January')).dy));
    });

    testWidgets('a flat group has no date column and no region', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_today(
        AstrEventListState.events,
        groups: const <AstrEventGroup>[
          AstrEventGroup(rows: <Widget>[
            AstrEventRow(name: 'Full Moon', glyph: TablerIcons.moon, time: '03:08'),
            AstrEventRow(name: 'March equinox', glyph: TablerIcons.calendar, time: '16:01'),
          ]),
        ],
      )));

      expect(_rows, findsNWidgets(2));
      expect(find.text('Thursday 14 January'), findsNothing);
      final Rect first = tester.getRect(_rows.first);
      expect(first.width, AstrLayout.w377 - _card);
      expect(find.byType(AstrGlassCard), findsOneWidget, reason: 'the whole section is one card');
      semantics.dispose();
    });

    testWidgets('a dated group is one labelled region and the date is heard once', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_upcoming()));

      expect(find.bySemanticsLabel('Thursday 14 January'), findsOneWidget);
      expect(find.bySemanticsLabel('Friday 15 January'), findsOneWidget);
      final SemanticsNode region = tester.getSemantics(find.bySemanticsLabel('Thursday 14 January'));
      expect(region.label, 'Thursday 14 January');
      semantics.dispose();
    });

    testWidgets('a night without weather keeps its clear-sky tags, with the note on each row', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: <AstrEventGroup>[_thursday(withNote: true), _friday])));

      // Per row (OPEN 8): the one rateable row carries the note; the list adds none of its own.
      expect(find.text('Clouds not included'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      expect(tester.widgetList<AstrPill>(_pill).where((AstrPill p) => p.text == 'Clouds not included'), isEmpty);
    });
  });

  group('empty period', () {
    testWidgets('is the header and one caption line, no rows and no pill', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.empty, caption: 'No events tonight')));

      expect(find.text('Events of today'), findsOneWidget);
      expect(find.text('No events tonight'), findsOneWidget);
      expect(_rows, findsNothing);
      expect(_pill, findsNothing);
      expect(_spinner, findsNothing);
    });

    testWidgets('Forecast words its own caption', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(state: AstrEventListState.empty, groups: const <AstrEventGroup>[], caption: 'No events in these seven nights')));

      expect(find.text('No events in these seven nights'), findsOneWidget);
    });

    test('needs its caption', () {
      expect(() => AstrEventList(title: 'Events of today', state: AstrEventListState.empty), throwsAssertionError);
    });

    testWidgets('refuses rows, so an empty period is never drawn with rows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(
        const AstrEventList(title: 'x', state: AstrEventListState.empty, caption: 'No events tonight', groups: <AstrEventGroup>[_friday]),
      ));

      expect(tester.takeException(), isAssertionError);
    });
  });

  group('source failure', () {
    testWidgets('is one quiet info pill with the existing words, and never the empty caption', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.failure)));

      expect(find.text('Couldn’t load this information. Try again.'), findsOneWidget);
      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      final AstrPill pill = tester.widget<AstrPill>(_pill);
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);
      expect(_rows, findsNothing);
      // An outage is never presented as a quiet night (T-19-06).
      expect(find.text('No events tonight'), findsNothing);
      expect(find.text('No events in these seven nights'), findsNothing);
      expect(find.text('Date not supported'), findsNothing);
    });

    testWidgets('the Retry shows only when the failure can recover, and calls once', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.failure)));
      expect(_retry, findsNothing);

      int presses = 0;
      await tester.pumpWidget(_host(_today(AstrEventListState.failure, onRetry: () => presses++)));
      expect(_retry, findsOneWidget);
      expect(tester.widget<AstrGlassTile>(_retry).icon, TablerIcons.rotate);
      await tester.tap(_retry);
      expect(presses, 1);
    });
  });

  group('unsupported date', () {
    testWidgets('the list is one quiet info pill with the existing words, never the empty caption or the failure words', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.unsupported)));

      expect(find.text('Date not supported'), findsOneWidget);
      expect(tester.widget<AstrPill>(_pill).quiet, isTrue);
      expect(_rows, findsNothing);
      expect(find.text('No events tonight'), findsNothing);
      expect(find.text(AstrEventList.failureWords), findsNothing);
      expect(_retry, findsNothing);
    });

    testWidgets('inside Forecast only that date shows the pill and the other dates keep their rows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: const <AstrEventGroup>[
        AstrEventGroup(label: 'Friday 15 January', unsupported: true),
        AstrEventGroup(
          label: 'Saturday 16 January',
          rows: <Widget>[AstrEventRow(name: 'Last quarter Moon', glyph: TablerIcons.moon, time: '09:05')],
        ),
      ])));

      expect(find.text('Date not supported'), findsOneWidget);
      expect(find.text('Friday 15 January'), findsOneWidget);
      expect(_rows, findsOneWidget);
      expect(find.text('Last quarter Moon'), findsOneWidget);
    });

    testWidgets('an unsupported date has no rows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: const <AstrEventGroup>[
        AstrEventGroup(
          label: 'Friday 15 January',
          unsupported: true,
          rows: <Widget>[AstrEventRow(name: 'a', glyph: TablerIcons.moon)],
        ),
      ])));

      expect(tester.takeException(), isAssertionError);
    });
  });

  group('no night', () {
    testWidgets('Home shows one pill under the header and keeps the informational events', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(
        AstrEventListState.noNight,
        caption: 'The sky does not get dark enough tonight',
        groups: const <AstrEventGroup>[
          AstrEventGroup(rows: <Widget>[
            AstrEventRow(name: 'Full Moon', glyph: TablerIcons.moon, time: '03:08'),
            AstrEventRow(name: 'Moon and Jupiter conjunction', glyph: TablerIcons.moon),
          ]),
        ],
      )));

      expect(find.text('The sky does not get dark enough tonight'), findsOneWidget);
      expect(tester.widget<AstrPill>(_pill).quiet, isTrue);
      expect(_rows, findsNWidgets(2));
      expect(find.text('03:08'), findsOneWidget);
      // The pill sits under the header and above the rows.
      expect(tester.getRect(_pill).top, greaterThan(tester.getRect(find.text('Events of today')).bottom));
      expect(tester.getRect(_pill).bottom, lessThan(tester.getRect(_rows.first).top));
    });

    testWidgets('a Forecast date carries its own pill before its rows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: <AstrEventGroup>[
        _thursday(note: 'The sky does not get dark enough'),
        _friday,
      ])));

      expect(find.text('The sky does not get dark enough'), findsOneWidget);
      expect(tester.getRect(find.text('The sky does not get dark enough')).bottom, lessThan(tester.getRect(_rows.first).top));
      expect(find.text('Thursday 14 January'), findsOneWidget);
    });

    test('needs its words', () {
      expect(() => AstrEventList(title: 'Events of today', state: AstrEventListState.noNight), throwsAssertionError);
    });
  });

  group('narrow width and large text', () {
    for (final double width in <double>[278, 360]) {
      for (final double scale in <double>[1, 2]) {
        testWidgets('at $width wide and $scale text the date is whole and nothing overflows', (WidgetTester tester) async {
          await tester.pumpWidget(_host(
            _upcoming(groups: <AstrEventGroup>[
              AstrEventGroup(
                label: 'Wednesday 28 December',
                rows: <Widget>[_rateable(_longName, note: 'Clouds not included', onMap: () {})],
              ),
            ]),
            width: width,
            scale: scale,
          ));

          expect(tester.takeException(), isNull);
          expect(tester.renderObject<RenderParagraph>(find.text('Wednesday 28 December')).didExceedMaxLines, isFalse);
          final Rect row = tester.getRect(_rows.first);
          expect(row.width, width - 2 * _card);
          expect(tester.getRect(find.text('Wednesday 28 December')).bottom, lessThanOrEqualTo(row.top));
          final Rect mark = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.decorative)));
          final Rect map = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && !w.decorative)));
          expect(mark.overlaps(map), isFalse);
          expect(map.right, lessThanOrEqualTo(row.right));
        });
      }
    }

    testWidgets('the heading stays centred with the spinner beside it', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_today(AstrEventListState.loading)));
      expect(tester.getCenter(find.text('Events of today')).dx, moreOrLessEquals(tester.getCenter(find.byType(AstrEventList)).dx, epsilon: 0.5));
    });
  });
}
