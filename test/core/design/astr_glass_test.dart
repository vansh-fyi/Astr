// The pressable states of the glass controls (website/AGENTS.md, Components,
// "States"): pressed squeezes to 0.97 and glows, hover lifts and glows, focus
// shows a ring only for the keyboard, disabled is Mag.m2, reduced motion drops
// the lift and the squeeze and keeps the glow. AstrHitTarget gives a compact
// control a 55 hit area. Mirrors app-ui.css `.app-tile`, `.app-button` and
// `.app-toggle`.
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool still = false}) => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: Center(child: child),
          ),
        ),
      ),
    );

Finder _inside<T>(Finder of) => find.descendant(of: of, matching: find.byType(T));

double _scale(WidgetTester tester, Finder control) => tester.widget<AnimatedScale>(_inside<AnimatedScale>(control)).scale;

BoxDecoration _decoration(WidgetTester tester, Finder control) =>
    tester.widget<AnimatedContainer>(_inside<AnimatedContainer>(control).first).decoration! as BoxDecoration;

/// The control's drawn box, after the lift and the squeeze.
Rect _box(WidgetTester tester, Finder control) => tester.getRect(_inside<AnimatedContainer>(control).first);

void main() {
  testWidgets('wrapping recovery button keeps its full label at 200 percent', (WidgetTester tester) async {
    int presses = 0;
    final Widget recovery = AstrGlassButton(label: 'Choose last known Location',
        wrapLabel: true, onPressed: () => presses++);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Center(
              child: SizedBox(width: AstrSpace.f144 + AstrSpace.f89, child: recovery),
            ),
          ),
        ),
      ),
    );
    final Finder label = find.text('Choose last known Location');
    final Text text = tester.widget<Text>(label);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.getSize(find.byType(AstrGlassButton)).height,
        greaterThan(AstrSize.control));
    expect(tester.takeException(), isNull);
    await tester.tap(label);
    expect(presses, 1);
  });
  final Finder tile = find.byType(AstrGlassTile);
  final Finder button = find.byType(AstrGlassButton);
  final Finder toggle = find.byType(AstrGlassToggle);

  group('pressed', () {
    for (final bool still in <bool>[false, true]) {
      testWidgets('tile squeezes${still ? ' only with motion' : ''} and glows while held', (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {}), still: still));
        expect(_scale(tester, tile), 1);
        expect(_decoration(tester, tile).boxShadow!.single.spreadRadius, -AstrSpace.f13);

        final TestGesture gesture = await tester.startGesture(tester.getCenter(tile));
        await tester.pump(kPressTimeout);
        await tester.pumpAndSettle();
        expect(_scale(tester, tile), still ? 1 : 0.97);
        final BoxShadow glow = _decoration(tester, tile).boxShadow!.single;
        expect(glow.spreadRadius, -AstrSpace.f8);
        expect(glow.color.a, closeTo(Mag.m0, 0.001));

        await gesture.up();
        await tester.pumpAndSettle();
        expect(_scale(tester, tile), 1);
        expect(_decoration(tester, tile).boxShadow!.single.spreadRadius, -AstrSpace.f13);
      });

      testWidgets('button squeezes${still ? ' only with motion' : ''} and glows while held', (WidgetTester tester) async {
        await tester.pumpWidget(_host(
            AstrGlassButton(label: 'Go', variant: AstrButtonVariant.glass, compact: true, onPressed: () {}),
            still: still));
        // A compact glass button is quiet: no glow at rest.
        expect(_decoration(tester, button).boxShadow, isNull);

        final TestGesture gesture = await tester.startGesture(tester.getCenter(button));
        await tester.pump(kPressTimeout);
        await tester.pumpAndSettle();
        expect(_scale(tester, button), still ? 1 : 0.97);
        final BoxShadow glow = _decoration(tester, button).boxShadow!.single;
        expect(glow.offset.dy, AstrSpace.f8);
        expect(glow.spreadRadius, -AstrSpace.f8);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(_scale(tester, button), 1);
        expect(_decoration(tester, button).boxShadow, isNull);
      });
    }

    testWidgets('a filled button glows harder while held', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', onPressed: () {})));
      expect(_decoration(tester, button).boxShadow!.single.spreadRadius, -AstrSpace.f8);
      final TestGesture gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(kPressTimeout);
      await tester.pumpAndSettle();
      final BoxShadow glow = _decoration(tester, button).boxShadow!.single;
      expect(glow.offset.dy, AstrSpace.f13);
      expect(glow.spreadRadius, -AstrSpace.f5);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('disabled', () {
    testWidgets('a tile without onPressed is dimmed, inert and reported disabled', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Star')));
      expect(tester.widget<Opacity>(_inside<Opacity>(tile).first).opacity, Mag.m2);
      await tester.tap(tile, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_scale(tester, tile), 1);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Star')),
        containsSemantics(label: 'Star', isButton: true, hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    });

    testWidgets('a button without onPressed is dimmed, inert and has no glow', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrGlassButton(label: 'Go')));
      expect(tester.widget<Opacity>(_inside<Opacity>(button).first).opacity, Mag.m2);
      expect(_decoration(tester, button).boxShadow, isNull);
      expect(tester.getSemantics(find.text('Go')), containsSemantics(isButton: true, hasEnabledState: true, isEnabled: false));
      semantics.dispose();
    });

    testWidgets('a toggle without onChanged is dimmed and reported disabled', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrGlassToggle(value: true, onChanged: null, label: 'Red mode')));
      expect(tester.widget<Opacity>(_inside<Opacity>(toggle).first).opacity, Mag.m2);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Red mode')),
        containsSemantics(hasToggledState: true, isToggled: true, hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    });
  });

  group('keyboard', () {
    testWidgets('Tab shows the focus ring, Enter and Space activate', (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', onPressed: () => presses++)));
      AstrFocusRing ring() => tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(button));
      expect(ring().visible, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ring().visible, isTrue);
      expect(ring().color, AstrTone.deepSpace.color);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(presses, 2);
    });

    testWidgets('a tile takes keyboard focus and activates', (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () => presses++)));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(tile)).visible, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(presses, 1);
    });

    testWidgets('a touch tap does not show the focus ring', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {})));
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(tile)).visible, isFalse);
    });
  });

  group('hover', () {
    Future<void> hover(WidgetTester tester, Finder control) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(control));
      await tester.pumpAndSettle();
    }

    for (final bool still in <bool>[false, true]) {
      testWidgets('tile ${still ? 'glows without lifting' : 'lifts and glows'} under the mouse', (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {}), still: still));
        final Rect rest = _box(tester, tile);
        await hover(tester, tile);
        expect(_decoration(tester, tile).boxShadow!.single.spreadRadius, -AstrSpace.f8);
        expect(_box(tester, tile).top, rest.top - (still ? 0 : AstrSpace.f3));
      });

      testWidgets('button ${still ? 'glows without lifting' : 'lifts and glows'} under the mouse', (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', onPressed: () {}), still: still));
        final Rect rest = _box(tester, button);
        await hover(tester, button);
        final BoxShadow glow = _decoration(tester, button).boxShadow!.single;
        expect(glow.offset.dy, AstrSpace.f13);
        expect(glow.spreadRadius, -AstrSpace.f5);
        expect(_box(tester, button).top, rest.top - (still ? 0 : AstrSpace.f2));
      });
    }

    testWidgets('a compact quiet button lifts but does not glow under the mouse', (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          AstrGlassButton(label: 'Go', variant: AstrButtonVariant.outline, compact: true, onPressed: () {})));
      await hover(tester, button);
      expect(_decoration(tester, button).boxShadow, isNull);
    });

    testWidgets('a disabled tile neither lifts nor glows', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Star')));
      final Rect rest = _box(tester, tile);
      await hover(tester, tile);
      expect(_decoration(tester, tile).boxShadow!.single.spreadRadius, -AstrSpace.f13);
      expect(_box(tester, tile).top, rest.top);
    });
  });

  group('AstrHitTarget', () {
    testWidgets('a compact tile answers a tap anywhere in 55 by 55, once', (WidgetTester tester) async {
      int presses = 0;
      void press() => presses++;
      await tester.pumpWidget(_host(AstrHitTarget(
        onPressed: press,
        child: AstrGlassTile(icon: Icons.star, label: 'Star', size: AstrTileSize.sm, onPressed: press),
      )));
      final Size target = tester.getSize(find.byType(AstrHitTarget));
      expect(target.width, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(target.height, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(tester.getSize(_inside<AnimatedContainer>(tile).first), const Size.square(AstrSpace.f34));

      // Inside the 55 box, outside the 34 tile.
      final Offset centre = tester.getCenter(tile);
      await tester.tapAt(centre + const Offset(AstrSpace.f21 + AstrSpace.f3, 0));
      await tester.pumpAndSettle();
      expect(presses, 1);

      await tester.tapAt(centre);
      await tester.pumpAndSettle();
      expect(presses, 2);

      // Outside the 55 box.
      await tester.tapAt(centre + const Offset(AstrSpace.f34, 0));
      await tester.pumpAndSettle();
      expect(presses, 2);
    });

    testWidgets('the margin adds no second semantics node', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrHitTarget(
        onPressed: () {},
        child: AstrGlassTile(icon: Icons.star, label: 'Star', size: AstrTileSize.sm, onPressed: () {}),
      )));
      expect(find.bySemanticsLabel('Star'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('selected glass button', () {
    testWidgets('fills with its tone, ink bold label, reported selected', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrGlassButton(
        label: 'Tonight',
        variant: AstrButtonVariant.glass,
        selected: true,
        onPressed: () {},
      )));
      final TextStyle style = tester.widget<Text>(find.text('Tonight')).style!;
      expect(style.fontWeight, FontWeight.w700);
      expect(style.color, AstrColors.spaceGrey[950]);
      final LinearGradient fill = _decoration(tester, button).gradient! as LinearGradient;
      expect(fill.colors.last, AstrTone.deepSpace.color);
      expect(tester.getSemantics(find.text('Tonight')), containsSemantics(isSelected: true, isButton: true));
      semantics.dispose();
    });

    testWidgets('unselected glass is a medium-weight label in the text role', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Tonight', variant: AstrButtonVariant.glass, onPressed: () {})));
      final TextStyle style = tester.widget<Text>(find.text('Tonight')).style!;
      expect(style.fontWeight, FontWeight.w500);
      expect(style.color, AstrColors.spaceGrey[50]);
    });
  });

  group('type steps', () {
    testWidgets('button labels are step 0, or -1 when compact', (WidgetTester tester) async {
      await tester.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        AstrGlassButton(label: 'Big', onPressed: () {}),
        AstrGlassButton(label: 'Small', compact: true, onPressed: () {}),
      ])));
      final TextStyle big = tester.widget<Text>(find.text('Big')).style!;
      final TextStyle small = tester.widget<Text>(find.text('Small')).style!;
      expect(big.fontSize, AstrType.s0);
      expect(big.height, AstrType.leading[2]);
      expect(small.fontSize, AstrType.sNeg1);
      expect(small.fontFamily, 'Satoshi');
    });

    testWidgets('text field input and hint are type steps', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SizedBox(
        width: AstrLayout.w233,
        child: AstrGlassTextField(label: 'Name', hintText: 'Home', compact: true),
      )));
      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.style!.fontSize, AstrType.sNeg1);
      expect(field.decoration!.hintStyle!.fontSize, AstrType.sNeg1);
      expect(tester.widget<Text>(find.text('Name')).style!.fontSize, AstrType.sNeg1);
    });
  });

  group('toggle', () {
    testWidgets('Enter and Space flip it and semantics follow the value', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      bool value = false;
      await tester.pumpWidget(_host(StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) => AstrGlassToggle(
          value: value,
          label: 'Red mode',
          onChanged: (bool next) => setState(() => value = next),
        ),
      )));
      expect(tester.getSemantics(find.bySemanticsLabel('Red mode')), containsSemantics(hasToggledState: true, isToggled: false));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(toggle)).visible, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(value, isTrue);
      expect(tester.getSemantics(find.bySemanticsLabel('Red mode')), containsSemantics(hasToggledState: true, isToggled: true));

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(value, isTrue);
      semantics.dispose();
    });

    testWidgets('the track glows while pressed', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassToggle(value: false, label: 'Red mode', onChanged: (_) {})));
      expect(_decoration(tester, toggle).boxShadow, isNull);
      final TestGesture gesture = await tester.startGesture(tester.getCenter(toggle));
      await tester.pump(kPressTimeout);
      await tester.pumpAndSettle();
      expect(_decoration(tester, toggle).boxShadow, isNotNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });
}
