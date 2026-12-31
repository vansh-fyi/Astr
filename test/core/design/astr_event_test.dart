// The event row (website/content/components/event-row.mdx, D-14 to D-16). One
// event as a static card row: a decorative round mark, the name in full, then
// exactly one line. An informational event shows its time only; a rateable event
// shows its visibility tag and viewing window. The one control is the trailing
// map button, drawn only when asked and named "Show on Sky Map, [name]". The row
// is never a button, and a long name shows in full at 200 percent text and at
// the narrowest width. Times are written in 24-hour form by the caller.
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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

const String _name = 'Moon and Jupiter conjunction';
const String _longName =
    'Moon and Venus close approach, low in the south-west with the Moon below the horizon for most of the night';

final Finder _row = find.byType(AstrListRow);
final Finder _mapTile = find.byWidgetPredicate((Widget w) => w is AstrGlassTile && !w.decorative);
final Finder _mark = find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.decorative);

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

int _occurrences(String text, String of) => of.allMatches(text).length;

void _noMap() {}

void main() {
  group('informational event', () {
    testWidgets('shows the name and the time and no tag', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(name: 'March equinox', glyph: TablerIcons.calendar, time: '16:01')));

      expect(find.text('March equinox'), findsOneWidget);
      expect(find.text('16:01'), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('an event with no resolvable time shows the name alone', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(name: 'March equinox', glyph: TablerIcons.calendar)));

      expect(find.text('March equinox'), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing);
      expect(tester.widget<AstrListRow>(_row).subtitle, isNull);
    });

    test('a row never carries both a time and a tag', () {
      expect(
        () => AstrEventRow(
          name: _name,
          glyph: TablerIcons.moon,
          time: '21:40',
          visibility: const AstrRowVisibility('Good', window: 'from 21:40'),
        ),
        throwsAssertionError,
      );
    });
  });

  group('rateable event', () {
    testWidgets('shows the tag, the window and the note once each', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        visibility: AstrRowVisibility('Good', window: 'from 21:40', note: 'Clouds not included'),
        onShowOnMap: _noMap,
      )));

      expect(find.text(_name), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('from 21:40'), findsOneWidget);
      expect(find.text('Clouds not included'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
      // The one line is the slot: no second time is drawn for the event.
      expect(tester.widget<AstrListRow>(_row).subtitle, isNull);
    });

    testWidgets('the tone reaches the pill and the word stays the meaning', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        visibility: AstrRowVisibility('Fair', window: 'until 04:02', tone: AstrTone.sodiumAirglow),
      )));

      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect(pill.tone, AstrTone.sodiumAirglow);
      expect(find.text('Fair'), findsOneWidget);
    });

    testWidgets('a pending event shows the quiet info pill with its words', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        visibility: AstrRowVisibility('Checking visibility', quiet: true),
      )));

      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);
      expect(find.text('Checking visibility'), findsOneWidget);
    });
  });

  group('map button', () {
    testWidgets('an event with no object draws no button and no placeholder', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrEventRow(name: 'March equinox', glyph: TablerIcons.calendar, time: '16:01')));

      expect(_mapTile, findsNothing);
      expect(find.byType(AstrHitTarget), findsNothing);
      expect(find.byIcon(TablerIcons.map), findsNothing);
      expect(tester.widget<AstrListRow>(_row).trailing, isNull);
    });

    testWidgets('with a callback it is one named control that calls it once', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int calls = 0;
      await tester.pumpWidget(_host(AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        visibility: const AstrRowVisibility('Good', window: 'from 21:40'),
        onShowOnMap: () => calls++,
      )));

      expect(_mapTile, findsOneWidget);
      expect(find.byIcon(TablerIcons.map), findsOneWidget);
      final Finder named = find.bySemanticsLabel('Show on Sky Map, $_name');
      expect(named, findsOneWidget);
      expect(tester.getSemantics(named), containsSemantics(isButton: true));
      // One control: the row itself is not merged into a button.
      expect(_buttons(tester), hasLength(1));
      expect(tester.getSemantics(_row), isNot(containsSemantics(isButton: true)));
      expect(tester.getSize(_mapTile), const Size.square(AstrSpace.f34));

      await tester.tap(_mapTile);
      await tester.pump();
      expect(calls, 1);
      semantics.dispose();
    });

    testWidgets('its hit area is 55 and a tap in the margin calls it once', (WidgetTester tester) async {
      int calls = 0;
      await tester.pumpWidget(_host(AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        time: '21:40',
        onShowOnMap: () => calls++,
      )));

      final Size hit = tester.getSize(find.byType(AstrHitTarget));
      expect(hit.width, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(hit.height, greaterThanOrEqualTo(AstrSize.touchTarget));
      // Outside the 34 tile, inside the 55 hit area.
      final Offset centre = tester.getCenter(_mapTile);
      await tester.tapAt(centre + const Offset(AstrSpace.f21, 0));
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('without a map button the tag stands at the end and its window is the one line', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AstrEventRow(
            name: 'Venus at greatest western elongation',
            glyph: TablerIcons.moon,
            visibility: AstrRowVisibility('Fair', window: 'from 04:39 in 4 days'),
          ),
        ),
      ));

      final AstrListRow row = tester.widget<AstrListRow>(find.byType(AstrListRow));
      expect(row.visibility, isNull);
      expect(row.subtitle, 'from 04:39 in 4 days');
      final Rect tag = tester.getRect(find.byType(AstrPill));
      expect(tag.left, greaterThan(tester.getRect(find.text('Venus at greatest western elongation')).right));
      expect(find.bySemanticsLabel(RegExp('Fair, from 04:39 in 4 days')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the map label is a parameter and still ends in the event name', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        time: '21:40',
        mapLabel: 'Open on the map',
        onShowOnMap: () {},
      )));

      expect(find.bySemanticsLabel('Open on the map, $_name'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('row semantics and states', () {
    testWidgets('the leading mark is round, decorative and not a button', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrEventRow(name: _name, glyph: TablerIcons.moon, time: '21:40')));

      final AstrGlassTile mark = tester.widget<AstrGlassTile>(_mark);
      expect(mark.round, isTrue);
      expect(mark.decorative, isTrue);
      expect(mark.size, AstrTileSize.sm);
      expect(mark.onPressed, isNull);
      expect(tester.getSize(_mark), const Size.square(AstrSpace.f34));
      // The mark's label is not spoken: the name is heard once, as the row's own text.
      expect(_occurrences(tester.getSemantics(_row).label, _name), 1);
      expect(_buttons(tester), isEmpty);
      expect(find.byType(AstrPressable), findsNothing);
      semantics.dispose();
    });

    testWidgets('the row is static: no press state, and the map button is its only control', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrEventRow(
        name: _name,
        glyph: TablerIcons.moon,
        visibility: const AstrRowVisibility('Good', window: 'from 21:40'),
        onShowOnMap: () {},
      )));

      final AstrListRow row = tester.widget<AstrListRow>(_row);
      expect(row.onPressed, isNull);
      expect(row.onLongPress, isNull);
      // Exactly one pressable in the whole row: the map tile's.
      expect(find.byType(AstrPressable), findsOneWidget);
      expect(
        find.descendant(of: _mapTile, matching: find.byType(AstrPressable)),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('long names', () {
    for (final ({String reason, double scale, double width}) c in <({String reason, double scale, double width})>[
      (reason: 'at 200 percent text', scale: 2.0, width: AstrLayout.w377),
      (reason: 'at the narrowest width, 320 logical pixels', scale: 1.0, width: 320),
      (reason: 'at 200 percent text and 320 logical pixels', scale: 2.0, width: 320),
    ]) {
      testWidgets('a four-line name shows in full ${c.reason} without an overflow', (WidgetTester tester) async {
        await tester.pumpWidget(_host(
          AstrEventRow(
            name: _longName,
            glyph: TablerIcons.moon,
            visibility: const AstrRowVisibility('Good', window: 'from 21:40', note: 'Clouds not included'),
            onShowOnMap: () {},
          ),
          width: c.width,
          scale: c.scale,
        ));

        expect(tester.takeException(), isNull);
        final Finder title = find.text(_longName);
        expect(title, findsOneWidget);
        final Text text = tester.widget<Text>(title);
        expect(text.maxLines, isNull);
        expect(text.overflow, isNull);

        // Wrapped onto several lines, none of them cut: the row grew to hold it.
        final Rect titleBox = tester.getRect(title);
        final Rect rowBox = tester.getRect(_row);
        expect(titleBox.height, greaterThan(AstrSpace.f34));
        expect(titleBox.bottom, lessThanOrEqualTo(rowBox.bottom));
        expect(rowBox.width, c.width);
        // Nothing runs sideways: the row's contents stay inside its width.
        expect(titleBox.right, lessThanOrEqualTo(rowBox.right));
        expect(tester.getRect(_mapTile).right, lessThanOrEqualTo(rowBox.right));
        // The tag, the window, the note and the map button are all still there.
        expect(find.text('Good'), findsOneWidget);
        expect(find.text('from 21:40'), findsOneWidget);
        expect(find.text('Clouds not included'), findsOneWidget);
        expect(_mapTile, findsOneWidget);
      });
    }
  });
}
