// The top bar (`AppNavBar variant="top"`, website/content/components/nav-bar.mdx):
// two equal fixed flanks around the logo, so the logo sits on the exact centre
// of the column; a place name that does not fit ends in an ellipsis on one
// line while the accessible label keeps the full name; the date pill is
// at least 68 (f55 and f13) wide and the gap inside the group AstrSpace.f3. Control height
// is unchanged (AstrSize.controlCompact). The compact controls' 55 hit area is
// an open item (focus-and-hit-targets.mdx) and is not asserted here.
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A one pixel transparent PNG, so the logo needs no asset bundle.
final Uint8List _logoBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// The width a flank must have: two arrow tiles, the date pill and two gaps.
const double _flank = AstrSize.controlCompact * 2 + AstrSpace.f55 + AstrSpace.f13 + AstrSpace.f3 * 2;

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
    testWidgets('the date pill is at least f55 and f13 wide and the gap inside the group is f3', (WidgetTester tester) async {
      await _pump(tester, date: 'M');
      expect(tester.getSize(_datePill).width, AstrSpace.f55 + AstrSpace.f13);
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

  group('a date is never cut (UAT 19, test 5)', () {
    for (final double scale in <double>[1, 1.3, 2, 3]) {
      testWidgets('at $scale text', (WidgetTester tester) async {
        for (final String date in <String>['Dec 30', 'Mar 28', 'Aug 20', 'Nov 26']) {
          await _pump(tester, date: date, textScale: scale);
          final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(date));
          expect(text.didExceedMaxLines, isFalse, reason: date);
          expect(text.size.width, greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: date);
          expect(_groupWidth(tester), lessThanOrEqualTo(_flank + 0.5));
          expect(tester.takeException(), isNull);
        }
      });
    }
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
      AstrNavTab(label: 'Home', icon: Icons.home, activeIcon: Icons.home),
      AstrNavTab(label: 'Objects in the catalogue', icon: Icons.star, activeIcon: Icons.star),
      AstrNavTab(label: 'Forecast', icon: Icons.cloud, activeIcon: Icons.cloud),
      AstrNavTab(label: 'Settings and preferences', icon: Icons.settings, activeIcon: Icons.settings),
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
            closeTo(centres[3].dx - centres[2].dx, 0.001));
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

  testWidgets('on a 334 bar (a 360 phone) the outer tiles keep 13 from the edge', (WidgetTester tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(334, 844);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AstrNavBar(
          tabs: const <AstrNavTab>[
            AstrNavTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
            AstrNavTab(label: 'Objects', icon: Icons.star_outline, activeIcon: Icons.star),
            AstrNavTab(label: 'Forecast', icon: Icons.cloud_outlined, activeIcon: Icons.cloud),
            AstrNavTab(label: 'Settings', icon: Icons.settings_outlined, activeIcon: Icons.settings),
          ],
          currentIndex: 0,
          onSelect: (int i) {},
        ),
      ),
    ));
    final Rect home = tester.getRect(find.widgetWithIcon(AstrGlassTile, Icons.home));
    final Rect settings = tester.getRect(find.widgetWithIcon(AstrGlassTile, Icons.settings_outlined));
    final Rect objects = tester.getRect(find.widgetWithIcon(AstrGlassTile, Icons.star_outline));
    final Rect forecast = tester.getRect(find.widgetWithIcon(AstrGlassTile, Icons.cloud_outlined));
    expect(home.left, AstrNavBar.sideMargin);
    expect(334 - settings.right, AstrNavBar.sideMargin);
    expect(forecast.left - objects.right, AstrSpace.f55);
  });

  testWidgets('tabs are icon-only 55 tiles with no drawn label',
      (WidgetTester tester) async {
    const List<AstrNavTab> tabs = <AstrNavTab>[
      AstrNavTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
      AstrNavTab(label: 'Objects', icon: Icons.star_outline, activeIcon: Icons.star),
      AstrNavTab(label: 'Forecast', icon: Icons.cloud_outlined, activeIcon: Icons.cloud),
      AstrNavTab(label: 'Settings', icon: Icons.settings_outlined, activeIcon: Icons.settings),
    ];
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(377, 844);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: AstrNavBar(
            tabs: tabs,
            currentIndex: 1,
            onSelect: (int i) {},
            actionIcon: Icons.map,
            actionLabel: 'Sky Map',
          ),
        ),
      ),
    ));
    expect(find.byType(AstrGlassTile), findsNWidgets(5));
    final Finder objects = find.widgetWithIcon(AstrGlassTile, Icons.star);
    final Finder home = find.widgetWithIcon(AstrGlassTile, Icons.home_outlined);
    expect(objects, findsOneWidget);
    expect(find.byIcon(Icons.star_outline), findsNothing);
    expect(home, findsOneWidget);
    expect(find.byIcon(Icons.home), findsNothing);
    expect(tester.getSize(objects), const Size.square(AstrSpace.f55));
    expect(tester.widget<Icon>(find.byIcon(Icons.star)).size, closeTo(AstrSpace.f55 * AstrLayout.minor, 0.001));
    final AstrGlassTile active = tester.widget<AstrGlassTile>(objects);
    expect(active.selected, isTrue);
    expect(active.tone, AstrTone.deepSpace);
    expect(tester.widget<AstrGlassTile>(home).selected, isFalse);
    // No tab label is drawn; the names are the tiles' accessible labels.
    for (final String name in <String>['Home', 'Objects', 'Forecast', 'Settings']) {
      expect(find.text(name), findsNothing);
    }
    expect(active.label, 'Objects');
    expect(find.text('Sky Map'), findsNothing);
  });

  testWidgets('bottom bar geometry at 377: 21 pair gaps, 89 under the notch, a 55 map tile with a 34 icon',
      (WidgetTester tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(377, 844);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: AstrNavBar(
            tabs: const <AstrNavTab>[
              AstrNavTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
              AstrNavTab(label: 'Objects', icon: Icons.star_outline, activeIcon: Icons.star),
              AstrNavTab(label: 'Forecast', icon: Icons.cloud_outlined, activeIcon: Icons.cloud),
              AstrNavTab(label: 'Settings', icon: Icons.settings_outlined, activeIcon: Icons.settings),
            ],
            currentIndex: 0,
            onSelect: (int i) {},
            actionIcon: Icons.map,
          ),
        ),
      ),
    ));
    Rect tile(IconData icon) => tester.getRect(find.widgetWithIcon(AstrGlassTile, icon));
    final Rect home = tile(Icons.home);
    final Rect objects = tile(Icons.star_outline);
    final Rect forecast = tile(Icons.cloud_outlined);
    final Rect settings = tile(Icons.settings_outlined);
    final Rect map = tile(Icons.map);
    expect(objects.left - home.right, AstrSpace.f21);
    expect(settings.left - forecast.right, AstrSpace.f21);
    expect(forecast.left - objects.right, AstrSpace.f89);
    expect(home.left, closeTo(377 - settings.right, 0.001));
    expect(home.left, AstrNavBar.sideMargin);
    expect(map.size, const Size.square(AstrSpace.f55));
    expect(tester.widget<Icon>(find.byIcon(Icons.map)).size, AstrSpace.f34);
    expect(map.center.dx, closeTo(377 / 2, 0.001));
    // The tile is centred on the bar's top edge, which is the overhang down, and
    // lies wholly inside the widget's box so all of it takes taps.
    expect(map.center.dy, closeTo(AstrNavBar.overhang, 0.001));
    expect(map.top, greaterThanOrEqualTo(0));
  });

  testWidgets('the whole map tile takes taps, its upper half above the bar as well as its lower',
      (WidgetTester tester) async {
    int opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: AstrNavBar(
            tabs: const <AstrNavTab>[
              AstrNavTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
              AstrNavTab(label: 'Objects', icon: Icons.star_outline, activeIcon: Icons.star),
              AstrNavTab(label: 'Forecast', icon: Icons.cloud_outlined, activeIcon: Icons.cloud),
              AstrNavTab(label: 'Settings', icon: Icons.settings_outlined, activeIcon: Icons.settings),
            ],
            currentIndex: 0,
            onSelect: (int i) {},
            actionIcon: Icons.map,
            onAction: () => opened++,
          ),
        ),
      ),
    ));
    final Rect map = tester.getRect(find.widgetWithIcon(AstrGlassTile, Icons.map));
    expect(map.top, lessThan(AstrNavBar.overhang), reason: 'the tile stands above the bar');
    for (final double dy in <double>[AstrSpace.f8, AstrSpace.f13, map.height - AstrSpace.f13, map.height - AstrSpace.f8]) {
      await tester.tapAt(Offset(map.center.dx, map.top + dy));
    }
    expect(opened, 4);
  });

  testWidgets('tapping a tab selects it: its tile fills and its icon turns filled', (WidgetTester tester) async {
    int current = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) => AstrNavBar(
              tabs: const <AstrNavTab>[
                AstrNavTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
                AstrNavTab(label: 'Objects', icon: Icons.star_outline, activeIcon: Icons.star),
                AstrNavTab(label: 'Forecast', icon: Icons.cloud_outlined, activeIcon: Icons.cloud),
                AstrNavTab(label: 'Settings', icon: Icons.settings_outlined, activeIcon: Icons.settings),
              ],
              currentIndex: current,
              onSelect: (int i) => setState(() => current = i),
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.star_outline), findsOneWidget);
    await tester.tap(find.byIcon(Icons.star_outline));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);
    expect(tester.widget<AstrGlassTile>(find.widgetWithIcon(AstrGlassTile, Icons.star)).selected, isTrue);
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
