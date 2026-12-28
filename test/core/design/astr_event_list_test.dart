// The events section (website/content/components/event-list.mdx, D-06, D-14,
// D-17). The section header, the event rows under it, one date column per date
// group, and six states that never share words: loading, events, empty,
// failure, unsupported and no night. The tests check each state, that the date
// is drawn once per group and heard once, that rows are never drawn outside the
// states that allow them (an outage is never a quiet night), and that the narrow
// form at 320 logical pixels and the side-by-side form at large text neither
// overflow, wrap the date column nor collide with the mark or the map button.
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
      weekday: 'Thu',
      day: '14',
      month: 'Jan',
      rows: <Widget>[
        _rateable('Moon and Jupiter conjunction', note: withNote ? 'Clouds not included' : null, onMap: () {}),
        const AstrEventRow(name: 'Full Moon', glyph: TablerIcons.moon, time: '03:08'),
      ],
      note: note,
    );

const AstrEventGroup _friday = AstrEventGroup(
  label: 'Friday 15 January',
  weekday: 'Fri',
  day: '15',
  month: 'Jan',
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

/// The text widget's paragraph draws on one line: it is as wide as its words.
void _expectOneLine(WidgetTester tester, String text) {
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: '$text wraps');
  expect(paragraph.didExceedMaxLines, isFalse, reason: '$text is cut');
}

/// The box the list is laid out in, centred on the test screen.
Rect _hostRect(WidgetTester tester) =>
    tester.getRect(find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(SizedBox)).first);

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
    testWidgets('the date shows once per group and later rows keep one left edge', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming()));

      expect(find.text('Thu'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('Jan'), findsNWidgets(2)); // one per group (Thu and Fri), never per row
      expect(find.text('Fri'), findsOneWidget);
      expect(_rows, findsNWidgets(3));

      final List<Rect> rows = tester.widgetList<AstrEventRow>(_rows).map((AstrEventRow w) => tester.getRect(find.byWidget(w))).toList();
      // The two rows of Thursday share a left edge, and so does Friday's: the empty cell is as wide as the column.
      expect(rows[0].left, rows[1].left);
      expect(rows[2].left, rows[0].left);
      // The column sits at the left, the rows to its right after the 13 gap.
      final Rect group = tester.getRect(find.byType(LayoutBuilder).first);
      expect(rows[0].left - group.left, AstrSize.mark + AstrSpace.f13);
      expect(tester.getRect(find.text('Thu')).left, group.left);
      // Rows of one group are 8 apart, groups are 13 apart.
      expect(rows[1].top - rows[0].bottom, AstrSpace.f8);
      expect(rows[2].top - rows[1].bottom, AstrSpace.f13);
    });

    testWidgets('one event reads the same as many', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: <AstrEventGroup>[_friday])));

      expect(find.text('Fri'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(_rows, findsOneWidget);
    });

    testWidgets('groups keep the order given', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming()));

      expect(tester.getTopLeft(find.text('Thu')).dy, lessThan(tester.getTopLeft(find.text('Fri')).dy));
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
      expect(find.text('Thu'), findsNothing);
      final Rect first = tester.getRect(_rows.first);
      expect(first.width, AstrLayout.w377);
      semantics.dispose();
    });

    test('a date is given whole or not at all', () {
      expect(() => AstrEventGroup(label: 'Friday 15 January'), throwsAssertionError);
    });

    testWidgets('a dated group is one labelled region and the date is heard once', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(_upcoming()));

      expect(find.bySemanticsLabel('Thursday 14 January'), findsOneWidget);
      expect(find.bySemanticsLabel('Friday 15 January'), findsOneWidget);
      // The column's own words are drawn and hidden from assistive technology.
      expect(find.bySemanticsLabel('Thu'), findsNothing);
      expect(find.bySemanticsLabel('14'), findsNothing);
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
        AstrEventGroup(label: 'Friday 15 January', weekday: 'Fri', day: '15', month: 'Jan', unsupported: true),
        AstrEventGroup(
          label: 'Saturday 16 January',
          weekday: 'Sat',
          day: '16',
          month: 'Jan',
          rows: <Widget>[AstrEventRow(name: 'Last quarter Moon', glyph: TablerIcons.moon, time: '09:05')],
        ),
      ])));

      expect(find.text('Date not supported'), findsOneWidget);
      expect(find.text('Fri'), findsOneWidget);
      expect(_rows, findsOneWidget);
      expect(find.text('Last quarter Moon'), findsOneWidget);
    });

    testWidgets('an unsupported date has no rows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_upcoming(groups: const <AstrEventGroup>[
        AstrEventGroup(
          label: 'Friday 15 January',
          weekday: 'Fri',
          day: '15',
          month: 'Jan',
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
      expect(find.text('Thu'), findsOneWidget);
    });

    test('needs its words', () {
      expect(() => AstrEventList(title: 'Events of today', state: AstrEventListState.noNight), throwsAssertionError);
    });
  });

  group('narrow width and large text', () {
    for (final ({String reason, double width, double scale}) c in <({String reason, double width, double scale})>[
      (reason: '320 logical pixels', width: 278, scale: 1),
      (reason: '320 logical pixels at 200 percent text', width: 278, scale: 2),
    ]) {
      testWidgets('at ${c.reason} the date is one line above its group and nothing collides', (WidgetTester tester) async {
        await tester.pumpWidget(_host(
          _upcoming(groups: <AstrEventGroup>[
            AstrEventGroup(
              label: 'Wednesday 28 December',
              weekday: 'Wed',
              day: '28',
              month: 'Dec',
              rows: <Widget>[_rateable(_longName, onMap: () {}), _rateable('Moon and Jupiter conjunction', onMap: () {})],
            ),
          ]),
          width: c.width,
          scale: c.scale,
        ));

        expect(tester.takeException(), isNull);
        for (final String word in <String>['Wed', '28', 'Dec']) {
          _expectOneLine(tester, word);
        }
        final Rect wed = tester.getRect(find.text('Wed'));
        final Rect day = tester.getRect(find.text('28'));
        final Rect dec = tester.getRect(find.text('Dec'));
        final Rect firstRow = tester.getRect(_rows.first);
        // One line above the rows: left to right, none over another, all above the first row.
        expect(wed.overlaps(day), isFalse);
        expect(day.overlaps(dec), isFalse);
        expect(wed.bottom, lessThanOrEqualTo(firstRow.top));
        expect(day.bottom, lessThanOrEqualTo(firstRow.top));
        // The rows take the whole width and run no further.
        expect(firstRow.width, c.width);
        for (final AstrEventRow row in tester.widgetList<AstrEventRow>(_rows)) {
          final Rect r = tester.getRect(find.byWidget(row));
          expect(r.left, greaterThanOrEqualTo(_hostRect(tester).left));
          expect(r.right, lessThanOrEqualTo(_hostRect(tester).right));
        }
        // Mark and map button of the first row are inside it and apart.
        final Rect mark = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.decorative)));
        final Rect map = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && !w.decorative)));
        expect(mark.overlaps(map), isFalse);
        expect(mark.right, lessThanOrEqualTo(firstRow.right));
        expect(map.right, lessThanOrEqualTo(firstRow.right));
        expect(map.overlaps(wed), isFalse);
      });
    }

    testWidgets('on a wider phone at 200 percent text the column grows and never wraps or touches a row', (WidgetTester tester) async {
      await tester.pumpWidget(_host(
        _upcoming(groups: <AstrEventGroup>[
          AstrEventGroup(
            label: 'Wednesday 28 December',
            weekday: 'Wed',
            day: '28',
            month: 'Dec',
            rows: <Widget>[_rateable('Moon and Jupiter conjunction', note: 'Clouds not included', onMap: () {})],
          ),
        ]),
        width: 360,
        scale: 2,
      ));

      expect(tester.takeException(), isNull);
      for (final String word in <String>['Wed', '28', 'Dec']) {
        _expectOneLine(tester, word);
      }
      final Rect row = tester.getRect(_rows.first);
      for (final String word in <String>['Wed', '28', 'Dec']) {
        final Rect box = tester.getRect(find.text(word));
        expect(box.overlaps(row), isFalse, reason: '$word touches the row');
        expect(box.right + AstrSpace.f13, lessThanOrEqualTo(row.left + 0.5));
      }
      final Rect mark = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.decorative)));
      final Rect map = tester.getRect(find.descendant(of: _rows.first, matching: find.byWidgetPredicate((Widget w) => w is AstrGlassTile && !w.decorative)));
      expect(mark.overlaps(map), isFalse);
      expect(row.right, lessThanOrEqualTo(_hostRect(tester).right));
    });

    testWidgets('the date moves above its group under 301 and beside it from 301', (WidgetTester tester) async {
      final AstrEventList list = _upcoming(groups: <AstrEventGroup>[_friday]);

      await tester.pumpWidget(_host(list, width: 300));
      expect(tester.getRect(find.text('Fri')).bottom, lessThanOrEqualTo(tester.getRect(_rows.first).top));

      await tester.pumpWidget(_host(list, width: 301));
      expect(tester.getRect(find.text('Fri')).right, lessThanOrEqualTo(tester.getRect(_rows.first).left));
    });
  });
}
