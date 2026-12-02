// The top bar (`AppNavBar variant="top"`, website/content/components/nav-bar.mdx):
// two equal fixed flanks around the logo, so the logo sits on the exact centre
// of the column; a place name that does not fit ends in an ellipsis on one
// line while the accessible label keeps the full name; the date pill is
// AstrSpace.f55 wide and the gap inside the group AstrSpace.f3. Control height
// is unchanged (AstrSize.controlCompact). The compact controls' 55 hit area is
// an open item (focus-and-hit-targets.mdx) and is not asserted here.
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A one pixel transparent PNG, so the logo needs no asset bundle.
final Uint8List _logoBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// The width a flank must have: two arrow tiles, the date pill and two gaps.
const double _flank = AstrSize.controlCompact * 2 + AstrSpace.f55 + AstrSpace.f3 * 2;

const String _long = 'Rothera Research Station, Adelaide Island';

/// 390 wide, the shell's f21 gutter either side, as `ScaffoldWithNavBar` hosts it.
Future<void> _pump(
  WidgetTester tester, {
  String location = 'Current Location',
  String date = 'Oct 10',
  double textScale = 1,
  double width = 390,
  bool handlers = true,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  void noop() {}
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 844), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
              child: AstrTopBar(
                location: location,
                date: date,
                logo: MemoryImage(_logoBytes),
                locationIcon: Icons.place,
                previousIcon: Icons.chevron_left,
                nextIcon: Icons.chevron_right,
                onLocation: handlers ? noop : null,
                onDate: handlers ? noop : null,
                onPreviousDay: handlers ? noop : null,
                onNextDay: handlers ? noop : null,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder get _locationPill => find.byType(AstrGlassButton).first;
Finder get _datePill => find.byType(AstrGlassButton).last;
Finder get _tiles => find.byType(AstrGlassTile);

/// Left edge of the previous tile to the right edge of the next tile.
double _groupWidth(WidgetTester tester) =>
    tester.getTopRight(_tiles.last).dx - tester.getTopLeft(_tiles.first).dx;

void main() {
  group('equal fixed flanks', () {
    for (final (String location, String date) in <(String, String)>[
      ('Current Location', 'Oct 10'),
      (_long, 'Oct 10'),
      ('Choose a location', 'Oct 10'),
      ('Current Location', 'May 28'),
      ('Current Location', 'Sep 3'),
    ]) {
      testWidgets('"$location" and "$date": pill and group are the group width', (WidgetTester tester) async {
        await _pump(tester, location: location, date: date);
        expect(tester.getSize(_locationPill).width, _flank);
        expect(_groupWidth(tester), _flank);
        expect(tester.getSize(_locationPill).width, _groupWidth(tester));
        expect(tester.takeException(), isNull);
      });

      testWidgets('"$location" and "$date": the logo sits on the column centre', (WidgetTester tester) async {
        await _pump(tester, location: location, date: date);
        final Offset logo = tester.getCenter(find.byType(Image));
        // The column runs from the gutter to the gutter.
        const double centre = (AstrSpace.f21 + (390 - AstrSpace.f21)) / 2;
        expect(logo.dx, closeTo(centre, 0.5));
        expect(tester.getSize(find.byType(Image)), const Size.square(AstrSpace.f34));
      });
    }

    testWidgets('on a column wider than 377 the flanks hold the edges of the 377 column', (WidgetTester tester) async {
      await _pump(tester, width: 600);
      final double left = tester.getTopLeft(_locationPill).dx;
      final double right = tester.getTopRight(_tiles.last).dx;
      expect(right - left, AstrLayout.w377);
      expect(tester.getCenter(find.byType(Image)).dx, closeTo(300, 0.5));
    });
  });

  group('date pill and group gap', () {
    testWidgets('the date pill is f55 wide and the gap inside the group is f3', (WidgetTester tester) async {
      await _pump(tester);
      expect(tester.getSize(_datePill).width, AstrSpace.f55);
      expect(tester.getTopLeft(_datePill).dx - tester.getTopRight(_tiles.first).dx, AstrSpace.f3);
      expect(tester.getTopLeft(_tiles.last).dx - tester.getTopRight(_datePill).dx, AstrSpace.f3);
    });

    testWidgets('control heights are unchanged: compact controls stay at 34', (WidgetTester tester) async {
      await _pump(tester);
      expect(tester.getSize(_datePill).height, AstrSize.controlCompact);
      expect(tester.getSize(_locationPill).height, AstrSize.controlCompact);
      expect(tester.getSize(_tiles.first), const Size.square(AstrSpace.f34));
    });
  });

  group('rounded location and date buttons', () {
    testWidgets('both buttons are compact rounded rectangles with the corner of a 34 tile',
        (WidgetTester tester) async {
      await _pump(tester);
      final List<AstrGlassButton> buttons =
          tester.widgetList<AstrGlassButton>(find.byType(AstrGlassButton)).toList();
      expect(buttons, hasLength(2));
      for (final AstrGlassButton b in buttons) {
        expect(b.rounded, isTrue);
        expect(b.compact, isTrue);
      }
      for (final Finder button in <Finder>[_locationPill, _datePill]) {
        final BoxDecoration d = tester
            .widget<AnimatedContainer>(
                find.descendant(of: button, matching: find.byType(AnimatedContainer)).first)
            .decoration! as BoxDecoration;
        expect(d.borderRadius, BorderRadius.circular(AstrRadius.f13));
      }
    });

    testWidgets('the tiles are unchanged and the controls stay 34 tall', (WidgetTester tester) async {
      await _pump(tester);
      expect(_tiles, findsNWidgets(2));
      for (final AstrGlassTile t in tester.widgetList<AstrGlassTile>(_tiles)) {
        expect(t.size, AstrTileSize.sm);
      }
      expect(tester.getSize(_tiles.first), const Size.square(AstrSize.controlCompact));
      expect(tester.getSize(_locationPill).height, AstrSize.controlCompact);
      expect(tester.getSize(_datePill).height, AstrSize.controlCompact);
    });
  });

  group('long place name', () {
    testWidgets('ends in an ellipsis on one line and the pill keeps its width', (WidgetTester tester) async {
      await _pump(tester, location: _long);
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(find.text(_long));
      expect(paragraph.maxLines, 1);
      expect(paragraph.overflow, TextOverflow.ellipsis);
      expect(paragraph.didExceedMaxLines, isTrue);
      expect(tester.getSize(_locationPill).width, _flank);
    });

    testWidgets('a short name is not truncated', (WidgetTester tester) async {
      await _pump(tester, location: 'Home');
      expect(tester.renderObject<RenderParagraph>(find.text('Home')).didExceedMaxLines, isFalse);
    });

    testWidgets('the accessible label keeps the full name', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pump(tester, location: _long);
      expect(tester.getSemantics(_locationPill).label, contains(_long));
      semantics.dispose();
    });

    testWidgets('nothing overflows at 200 percent text and the flanks stay equal', (WidgetTester tester) async {
      await _pump(tester, location: _long, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_locationPill).width, _flank);
      expect(_groupWidth(tester), _flank);
      expect(tester.getCenter(find.byType(Image)).dx, closeTo(195, 0.5));
    });
  });

  group('states', () {
    testWidgets('with no handler a control is disabled', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pump(tester, handlers: false);
      for (final String label in <String>['Previous day', 'Next day']) {
        expect(tester.getSemantics(find.bySemanticsLabel(label)).flagsCollection.isEnabled, isFalse);
      }
      expect(tester.getSemantics(_locationPill).flagsCollection.isEnabled, isFalse);
      expect(tester.getSemantics(_datePill).flagsCollection.isEnabled, isFalse);
      semantics.dispose();
    });

    testWidgets('each control calls its own handler', (WidgetTester tester) async {
      final List<String> calls = <String>[];
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
                child: AstrTopBar(
                  location: 'Home',
                  date: 'Oct 10',
                  logo: MemoryImage(_logoBytes),
                  locationIcon: Icons.place,
                  previousIcon: Icons.chevron_left,
                  nextIcon: Icons.chevron_right,
                  onLocation: () => calls.add('location'),
                  onDate: () => calls.add('date'),
                  onPreviousDay: () => calls.add('previous'),
                  onNextDay: () => calls.add('next'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(_locationPill);
      await tester.tap(_datePill);
      await tester.tap(_tiles.first);
      await tester.tap(_tiles.last);
      expect(calls, <String>['location', 'date', 'previous', 'next']);
    });
  });

  testWidgets('bottom tabs mirror around the notch and keep their tap margins',
      (WidgetTester tester) async {
    const List<AstrNavTab> tabs = <AstrNavTab>[
      AstrNavTab(label: 'Home', icon: Icons.home),
      AstrNavTab(label: 'Objects in the catalogue', icon: Icons.star),
      AstrNavTab(label: 'Forecast', icon: Icons.cloud),
      AstrNavTab(label: 'Settings and preferences', icon: Icons.settings),
    ];
    final List<int> selections = <int>[];
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final double width in <double>[294, 377]) {
      tester.view.physicalSize = Size(width, 844);
      List<double>? originalCentres;
      for (final double scale in <double>[1, 2]) {
        await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 844),
                textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: AstrNavBar(
                tabs: tabs,
                currentIndex: 0,
                onSelect: selections.add,
                actionIcon: Icons.map,
              ),
            ),
          ),
        ));
        final double centre = tester
            .getCenter(find.widgetWithIcon(AstrGlassTile, Icons.map))
            .dx;
        final List<Offset> centres = <Offset>[
          for (final AstrNavTab tab in tabs)
            tester.getCenter(find.widgetWithIcon(AstrGlassTile, tab.icon)),
        ];
        expect(centres[0].dx + centres[3].dx, closeTo(centre * 2, 0.001));
        expect(centres[1].dx + centres[2].dx, closeTo(centre * 2, 0.001));
        expect(centres[1].dx - centres[0].dx,
            closeTo(AstrSize.touchTarget, 0.001));
        expect(centres[3].dx - centres[2].dx,
            closeTo(AstrSize.touchTarget, 0.001));
        final List<double> positions = centres.map((Offset point) => point.dx).toList();
        originalCentres ??= positions;
        expect(positions, originalCentres);

        selections.clear();
        for (final Offset point in centres) {
          await tester.tapAt(point + const Offset(AstrSpace.f21, 0));
        }
        expect(selections, <int>[0, 1, 2, 3]);
      }
    }
  });

  group('AstrNavBar tab label timing', () {
    Future<AnimatedDefaultTextStyle> label(WidgetTester tester, {required bool still}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Scaffold(
              body: AstrNavBar(
                tabs: const <AstrNavTab>[
                  AstrNavTab(label: 'Home', icon: Icons.home),
                  AstrNavTab(label: 'Objects', icon: Icons.star),
                  AstrNavTab(label: 'Forecast', icon: Icons.cloud),
                  AstrNavTab(label: 'Settings', icon: Icons.settings),
                ],
                currentIndex: 0,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      return tester.widget<AnimatedDefaultTextStyle>(
          find.ancestor(of: find.text('Home'), matching: find.byType(AnimatedDefaultTextStyle)).first);
    }

    testWidgets('colour and glow take f21 on orbit out', (WidgetTester tester) async {
      final AnimatedDefaultTextStyle text = await label(tester, still: false);
      expect(text.duration, AstrTime.f21);
      expect(text.curve, AstrCurves.orbitOut);
    });

    testWidgets('reduced motion keeps colour and glow at f21 (nothing moves)', (WidgetTester tester) async {
      final AnimatedDefaultTextStyle text = await label(tester, still: true);
      expect(text.duration, AstrTime.f21);
      expect(text.curve, AstrCurves.orbitOut);
    });

    testWidgets('changing the active tab lights the label within f21', (WidgetTester tester) async {
      int current = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) => AstrNavBar(
                tabs: const <AstrNavTab>[
                  AstrNavTab(label: 'Home', icon: Icons.home),
                  AstrNavTab(label: 'Objects', icon: Icons.star),
                  AstrNavTab(label: 'Forecast', icon: Icons.cloud),
                  AstrNavTab(label: 'Settings', icon: Icons.settings),
                ],
                currentIndex: current,
                onSelect: (int i) => setState(() => current = i),
              ),
            ),
          ),
        ),
      );
      final Finder objects = find.ancestor(of: find.text('Objects'), matching: find.byType(AnimatedDefaultTextStyle)).first;
      final Color before = tester.widget<AnimatedDefaultTextStyle>(objects).style.color!;
      await tester.tap(find.text('Objects'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(); // the controller starts on the next frame
      await tester.pump(AstrTime.f21);
      await tester.pump(AstrTime.f21);
      expect(tester.widget<AnimatedDefaultTextStyle>(objects).style.color, isNot(before));
      await tester.pumpAndSettle();
    });
  });

  group('AstrGlassButton snug', () {
    Future<double> labelWidth(WidgetTester tester, {required bool snug}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: AstrSpace.f55,
                child: AstrGlassButton(label: 'AAA', compact: true, snug: snug, onPressed: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(); // the padding animates when the same button changes
      return tester.getSize(find.text('AAA')).width;
    }

    testWidgets('side padding steps down to f5 so a label fits a f55 control', (WidgetTester tester) async {
      final double snug = await labelWidth(tester, snug: true);
      final double regular = await labelWidth(tester, snug: false);
      // Ahem draws each glyph one font size (13) wide: three glyphs need 39.
      expect(snug, closeTo(39, 0.5));
      expect(regular, lessThan(snug));
    });
  });
}
