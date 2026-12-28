// The pressable states of the glass controls (website/AGENTS.md, Components,
// "States"): pressed squeezes to 0.97 and glows, hover lifts and glows, focus
// shows a ring only for the keyboard, disabled is Mag.m2, reduced motion drops
// the lift and the squeeze and keeps the glow. AstrHitTarget gives a compact
// control a 55 hit area. Mirrors app-ui.css `.app-tile`, `.app-button` and
// `.app-toggle`. Timing follows the Time page (`AstrTime`, `AstrCurves`): the
// lift and the squeeze take f13, the glow and the colour f21, the toggle thumb
// f21 (f13 compact), on the orbit curves of the signed motion map. A clearable
// text field draws the small space grey tile named Clear in its 55 hit target
// while it holds text: a press or Escape empties it and keeps focus, and Escape
// on an empty field goes on to the ancestors (text-field.mdx, "Clear button").
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_time.dart';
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

  // Phase 19 (D-14): a decorative tile is a mark, not a control.
  group('decorative tile', () {
    Future<void> hover(WidgetTester tester, Finder control) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(control));
      await tester.pumpAndSettle();
    }

    testWidgets('is not a button, draws no pressable and is excluded from semantics', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Meteor shower', decorative: true)));
      expect(tester.takeException(), isNull);
      expect(_inside<AstrPressable>(tile), findsNothing);
      expect(find.bySemanticsLabel('Meteor shower'), findsNothing);
      expect(find.descendant(of: tile, matching: find.byType(ExcludeSemantics)), findsWidgets);
      expect(find.byWidgetPredicate((Widget w) => w is Semantics && (w.properties.button ?? false)), findsNothing);
      semantics.dispose();
    });

    testWidgets('draws at full strength, not at the disabled opacity', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Star', decorative: true)));
      expect(_inside<Opacity>(tile), findsNothing);
      expect(find.ancestor(of: tile, matching: find.byType(Opacity)), findsNothing);
      expect(tester.getSize(tile), const Size.square(AstrSize.touchTarget));
    });

    testWidgets('has no hover or press state', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Star', decorative: true)));
      final Rect rest = _box(tester, tile);
      await hover(tester, tile);
      expect(_box(tester, tile), rest);
      expect(_decoration(tester, tile).boxShadow!.single.spreadRadius, -AstrSpace.f13);
      final TestGesture press = await tester.startGesture(tester.getCenter(tile));
      await tester.pump();
      expect(_box(tester, tile), rest);
      expect(_inside<AnimatedScale>(tile), findsNothing);
      await press.up();
    });

    testWidgets('takes round and size md, and keeps its tone', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrGlassTile(
          icon: Icons.star,
          label: 'Star',
          decorative: true,
          round: true,
          tone: AstrTone.auroraGreen)));
      expect(tester.getSize(tile), Size.square(AstrTileSize.md.edge));
      final BoxDecoration decoration = _decoration(tester, tile);
      expect(decoration.borderRadius, BorderRadius.circular(AstrTileSize.md.edge / 2));
      expect((decoration.border! as Border).top.color, AstrTone.auroraGreen.color.withValues(alpha: Mag.m3));
    });

    testWidgets('is the same tile as the enabled one, apart from interactivity', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {})));
      final BoxDecoration enabled = _decoration(tester, tile);
      await tester.pumpWidget(_host(const AstrGlassTile(icon: Icons.star, label: 'Star', decorative: true)));
      expect(_decoration(tester, tile), enabled);
    });

    test('a decorative tile with a press callback is refused', () {
      expect(() => AstrGlassTile(icon: Icons.star, label: 'Star', decorative: true, onPressed: () {}), throwsAssertionError);
    });

    testWidgets('an enabled tile is unchanged: a button, pressable, full strength', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {})));
      expect(_inside<AstrPressable>(tile), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Star')),
        containsSemantics(label: 'Star', isButton: true, hasEnabledState: true, isEnabled: true),
      );
      semantics.dispose();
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

  group('rounded button', () {
    BorderRadius corner(WidgetTester tester) =>
        _decoration(tester, button).borderRadius! as BorderRadius;

    testWidgets('the default button keeps the pill radius', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', onPressed: () {})));
      expect(corner(tester), BorderRadius.circular(AstrRadius.f34 * 2));
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', compact: true, onPressed: () {})));
      expect(corner(tester), BorderRadius.circular(AstrRadius.f34 * 2));
    });

    testWidgets('rounded takes f21 when medium and f13 when compact, the corner of a tile of its height',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', rounded: true, onPressed: () {})));
      expect(corner(tester), BorderRadius.circular(AstrRadius.f21));
      expect(AstrRadius.f21, closeTo(AstrSize.control * AstrLayout.minor, 0.5));
      expect(_box(tester, button).height, AstrSize.control);

      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', rounded: true, compact: true, onPressed: () {})));
      await tester.pumpAndSettle(); // the container animates its size
      expect(corner(tester), BorderRadius.circular(AstrRadius.f13));
      expect(AstrRadius.f13, closeTo(AstrSize.controlCompact * AstrLayout.minor, 0.5));
      expect(_box(tester, button).height, AstrSize.controlCompact);
    });

    testWidgets('the focus ring follows the rounded corner and the label step is unchanged',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', rounded: true, compact: true, onPressed: () {})));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final AstrFocusRing ring = tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(button));
      expect(ring.visible, isTrue);
      expect(ring.radius, BorderRadius.circular(AstrRadius.f13));
      final TextStyle style = tester.widget<Text>(find.text('Go')).style!;
      expect(style.fontSize, AstrType.sNeg1);
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', rounded: true, onPressed: () {})));
      expect(tester.widget<Text>(find.text('Go')).style!.fontSize, AstrType.s0);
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
  group('timing', () {
    AnimatedScale scaleOf(WidgetTester tester, Finder control) => tester.widget<AnimatedScale>(_inside<AnimatedScale>(control));
    TweenAnimationBuilder<double> liftOf(WidgetTester tester, Finder control) =>
        tester.widget<TweenAnimationBuilder<double>>(_inside<TweenAnimationBuilder<double>>(control).first);
    AnimatedContainer surfaceOf(WidgetTester tester, Finder control) =>
        tester.widget<AnimatedContainer>(_inside<AnimatedContainer>(control).first);

    for (final bool still in <bool>[false, true]) {
      testWidgets('tile and button: squeeze and lift take f13, glow takes f21, on orbit out${still ? ' (still: glow only)' : ''}',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(
            Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {}),
              AstrGlassButton(label: 'Go', onPressed: () {}),
            ]),
            still: still));
        final Duration move = still ? Duration.zero : AstrTime.f13;
        for (final Finder control in <Finder>[tile, button]) {
          expect(scaleOf(tester, control).duration, move);
          expect(scaleOf(tester, control).curve, AstrCurves.orbitOut);
          expect(liftOf(tester, control).duration, move);
          expect(liftOf(tester, control).curve, AstrCurves.orbitOut);
          // The glow and the colour keep their ladder step, also under reduced motion.
          expect(surfaceOf(tester, control).duration, AstrTime.f21);
          expect(surfaceOf(tester, control).curve, AstrCurves.orbitOut);
        }
      });
    }

    testWidgets('press and release are symmetric: the squeeze lands within f13 both ways', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {})));
      final TestGesture gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump(kPressTimeout);
      expect(scaleOf(tester, tile).duration, AstrTime.f13);
      await tester.pump(); // the controller starts on the next frame
      await tester.pump(AstrTime.f13);
      expect(tester.getRect(_inside<AnimatedContainer>(tile).first).width, closeTo(AstrSize.touchTarget * 0.97, 0.01));
      await gesture.up();
      await tester.pump();
      expect(scaleOf(tester, tile).duration, AstrTime.f13);
      await tester.pump();
      await tester.pump(AstrTime.f13);
      expect(tester.getRect(_inside<AnimatedContainer>(tile).first).width, closeTo(AstrSize.touchTarget, 0.01));
      await tester.pumpAndSettle();
    });

    testWidgets('the glow of a held tile completes within f21 and not before', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassTile(icon: Icons.star, label: 'Star', onPressed: () {})));
      final TestGesture gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump(kPressTimeout);
      await tester.pump(AstrTime.f21 ~/ 2);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(AstrTime.f21);
      await tester.pump(AstrTime.f21);
      expect(tester.hasRunningAnimations, isFalse);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('the hover lift of a button takes f13 on orbit out', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassButton(label: 'Go', onPressed: () {})));
      final Rect rest = _box(tester, button);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(button));
      await tester.pump();
      expect(liftOf(tester, button).duration, AstrTime.f13);
      await tester.pump(AstrTime.f13);
      expect(_box(tester, button).top, rest.top - AstrSpace.f2);
    });

    for (final bool compact in <bool>[false, true]) {
      testWidgets('toggle${compact ? ' (compact)' : ''}: thumb travels in ${compact ? 'f13' : 'f21'} on orbit in-out, track colour in f21 on orbit out',
          (WidgetTester tester) async {
        bool value = false;
        await tester.pumpWidget(_host(StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) => AstrGlassToggle(
            value: value,
            compact: compact,
            label: 'Red mode',
            onChanged: (bool next) => setState(() => value = next),
          ),
        )));
        final AnimatedAlign thumb = tester.widget<AnimatedAlign>(_inside<AnimatedAlign>(toggle));
        expect(thumb.duration, compact ? AstrTime.f13 : AstrTime.f21);
        expect(thumb.curve, AstrCurves.orbitInOut);
        expect(surfaceOf(tester, toggle).duration, AstrTime.f21);
        expect(surfaceOf(tester, toggle).curve, AstrCurves.orbitOut);

        final Finder knob = find.descendant(of: toggle, matching: find.byType(Padding));
        final double left = tester.getTopLeft(knob.last).dx;
        await tester.tap(toggle);
        await tester.pump();
        await tester.pump(); // the controller starts on the next frame
        await tester.pump((compact ? AstrTime.f13 : AstrTime.f21) ~/ 2);
        final double midway = tester.getTopLeft(knob.last).dx;
        expect(midway, greaterThan(left));
        await tester.pump(compact ? AstrTime.f13 : AstrTime.f21);
        final double arrived = tester.getTopLeft(knob.last).dx;
        // 21 units of travel on the 55 by 34 track, 13 on the 34 by 21 track.
        expect(arrived - left, closeTo(compact ? AstrSpace.f13 : AstrSpace.f21, 0.01));
        expect(midway, lessThan(arrived));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('toggle under reduced motion: the thumb jumps, the track colour keeps f21', (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrGlassToggle(value: true, label: 'Red mode', onChanged: (_) {}), still: true));
      expect(tester.widget<AnimatedAlign>(_inside<AnimatedAlign>(toggle)).duration, Duration.zero);
      expect(surfaceOf(tester, toggle).duration, AstrTime.f21);
    });

    for (final bool still in <bool>[false, true]) {
      testWidgets('toggle thumb colour changes over f21 on orbit out${still ? ', kept under reduced motion' : ''}',
          (WidgetTester tester) async {
        bool value = false;
        await tester.pumpWidget(_host(
            StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) => AstrGlassToggle(
                value: value,
                label: 'Red mode',
                onChanged: (bool next) => setState(() => value = next),
              ),
            ),
            still: still));
        // The track is the first animated container, the thumb the last.
        final Finder thumb = _inside<AnimatedContainer>(toggle).last;
        final AnimatedContainer widget = tester.widget<AnimatedContainer>(thumb);
        expect(widget.duration, AstrTime.f21);
        expect(widget.curve, AstrCurves.orbitOut);
        Color painted() => (tester.widget<DecoratedBox>(find.descendant(of: thumb, matching: find.byType(DecoratedBox))).decoration as BoxDecoration).color!;
        final Color before = painted();
        expect(before, AstrColors.spaceGrey[300]);
        await tester.tap(toggle);
        await tester.pump();
        await tester.pump(); // the controller starts on the next frame
        await tester.pump(AstrTime.f21 ~/ 2);
        // Halfway the thumb is between the two colours, so it is animating.
        expect(painted(), isNot(before));
        expect(painted(), isNot(AstrColors.spaceGrey[950]));
        await tester.pump(AstrTime.f21);
        expect(painted(), AstrColors.spaceGrey[950]);
        await tester.pumpAndSettle();
      });
    }
  });

  group('text field clear', () {
    Widget field({TextEditingController? controller, ValueChanged<String>? onChanged, bool clearable = true, bool enabled = true}) =>
        SizedBox(
          width: AstrLayout.w233,
          child: AstrGlassTextField(
            label: 'Search',
            controller: controller,
            onChanged: onChanged,
            clearable: clearable,
            clearIcon: Icons.close,
            enabled: enabled,
          ),
        );

    /// Hosts [child] under an Actions that counts DismissIntent, as a menu or sheet would.
    Widget dismissable(Widget child, VoidCallback onDismiss) => _host(Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(onInvoke: (DismissIntent intent) {
              onDismiss();
              return null;
            }),
          },
          child: child,
        ));

    bool focused(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
    String text(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    testWidgets('the Clear tile shows only with text: small, space grey, in a 55 hit target', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(field()));
      expect(find.byType(AstrGlassTile), findsNothing);

      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();
      expect(find.byType(AstrGlassTile), findsOneWidget);
      final AstrGlassTile tile = tester.widget<AstrGlassTile>(find.byType(AstrGlassTile));
      expect(tile.label, 'Clear');
      expect(tile.size, AstrTileSize.sm);
      expect(tile.tone, AstrTone.spaceGrey);
      expect(tester.getSize(_inside<AnimatedContainer>(find.byType(AstrGlassTile)).first), const Size.square(AstrSpace.f34));
      final Finder target = find.ancestor(of: find.byType(AstrGlassTile), matching: find.byType(AstrHitTarget));
      expect(target, findsOneWidget);
      expect(tester.getSize(target).width, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(tester.getSize(target).height, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(find.bySemanticsLabel('Clear'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a tap on the tile clears, reports empty, hides the tile and keeps focus', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await tester.pumpWidget(_host(field(onChanged: changes.add)));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AstrGlassTile));
      await tester.pumpAndSettle();
      expect(text(tester), isEmpty);
      expect(changes.last, '');
      expect(find.byType(AstrGlassTile), findsNothing);
      expect(focused(tester), isTrue);
    });

    testWidgets('a tap in the 55 hit area outside the 34 tile clears as well', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await tester.pumpWidget(_host(field(onChanged: changes.add)));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();

      await tester.tapAt(tester.getCenter(find.byType(AstrGlassTile)) + const Offset(0, AstrSpace.f21));
      await tester.pumpAndSettle();
      expect(text(tester), isEmpty);
      expect(changes.last, '');
      expect(find.byType(AstrGlassTile), findsNothing);
      expect(focused(tester), isTrue);
    });

    testWidgets('Escape clears first and stops; on an empty field it goes to the ancestors', (WidgetTester tester) async {
      int dismissed = 0;
      await tester.pumpWidget(dismissable(field(), () => dismissed++));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(text(tester), isEmpty);
      expect(focused(tester), isTrue);
      expect(dismissed, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(dismissed, 1);
    });

    testWidgets('not clearable: no tile, and Escape keeps the text and reaches the ancestors', (WidgetTester tester) async {
      int dismissed = 0;
      await tester.pumpWidget(dismissable(field(clearable: false), () => dismissed++));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();
      expect(find.byType(AstrGlassTile), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(text(tester), 'M31');
      expect(dismissed, 1);
    });

    testWidgets('a disabled field holding text draws no tile', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController(text: 'Vega');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(field(controller: controller, enabled: false)));
      expect(find.byType(AstrGlassTile), findsNothing);
    });

    testWidgets('a caller controller set from outside shows and hides the tile', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(field(controller: controller)));
      expect(find.byType(AstrGlassTile), findsNothing);

      controller.text = 'Vega';
      await tester.pumpAndSettle();
      expect(find.byType(AstrGlassTile), findsOneWidget);

      controller.clear();
      await tester.pumpAndSettle();
      expect(find.byType(AstrGlassTile), findsNothing);
    });

    testWidgets('the field keeps its height when the tile appears', (WidgetTester tester) async {
      await tester.pumpWidget(_host(field()));
      final double empty = tester.getSize(find.byType(TextField)).height;
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();
      expect(find.byType(AstrGlassTile), findsOneWidget);
      expect(tester.getSize(find.byType(TextField)).height, empty);
    });

    test('clearable needs a clearIcon, a single line and the default size', () {
      final bool on = DateTime.now().millisecondsSinceEpoch > 0;
      expect(() => AstrGlassTextField(label: 'Search', clearable: on), throwsAssertionError);
      expect(() => AstrGlassTextField(label: 'Search', clearable: on, clearIcon: Icons.close, compact: true), throwsAssertionError);
      expect(() => AstrGlassTextField(label: 'Search', clearable: on, clearIcon: Icons.close, maxLines: 3), throwsAssertionError);
    });
  });

  group('text field submit', () {
    Widget field({List<String>? submitted, bool withSubmit = true, TextInputAction? action, bool clearable = false, bool enabled = true, TextEditingController? controller}) =>
        SizedBox(
          width: AstrLayout.w233,
          child: AstrGlassTextField(
            label: 'Search',
            controller: controller,
            onSubmitted: withSubmit ? (submitted ?? <String>[]).add : null,
            textInputAction: action,
            clearable: clearable,
            clearIcon: clearable ? Icons.close : null,
            enabled: enabled,
          ),
        );

    TextField widgetField(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField));
    bool focused(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

    testWidgets('a field with onSubmitted asks the keyboard for Search', (WidgetTester tester) async {
      await tester.pumpWidget(_host(field()));
      expect(widgetField(tester).textInputAction, TextInputAction.search);
    });

    testWidgets('a caller textInputAction wins over the Search default', (WidgetTester tester) async {
      await tester.pumpWidget(_host(field(action: TextInputAction.go)));
      expect(widgetField(tester).textInputAction, TextInputAction.go);
    });

    testWidgets('without onSubmitted nothing changes: no action, no submit callback', (WidgetTester tester) async {
      await tester.pumpWidget(_host(field(withSubmit: false)));
      expect(widgetField(tester).textInputAction, isNull);
      expect(widgetField(tester).onSubmitted, isNull);
      expect(widgetField(tester).onEditingComplete, isNull);
    });

    testWidgets('the Search action submits the text once and keeps focus and text', (WidgetTester tester) async {
      final List<String> submitted = <String>[];
      await tester.pumpWidget(_host(field(submitted: submitted)));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.showKeyboard(find.byType(TextField));
      expect(focused(tester), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(submitted, <String>['M31']);
      expect(focused(tester), isTrue);
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'M31');
    });

    testWidgets('typing alone submits nothing', (WidgetTester tester) async {
      final List<String> submitted = <String>[];
      await tester.pumpWidget(_host(field(submitted: submitted)));
      await tester.enterText(find.byType(TextField), 'M');
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();
      expect(submitted, isEmpty);
    });

    testWidgets('after Clear the field keeps focus, submits nothing, and a later Search submits the new text', (WidgetTester tester) async {
      final List<String> submitted = <String>[];
      await tester.pumpWidget(_host(field(submitted: submitted, clearable: true)));
      await tester.enterText(find.byType(TextField), 'M31');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AstrGlassTile));
      await tester.pumpAndSettle();
      expect(submitted, isEmpty);
      expect(focused(tester), isTrue);

      await tester.enterText(find.byType(TextField), 'Vega');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(submitted, <String>['Vega']);
      expect(focused(tester), isTrue);
    });

    testWidgets('a disabled field cannot be submitted', (WidgetTester tester) async {
      final List<String> submitted = <String>[];
      final TextEditingController controller = TextEditingController(text: 'Vega');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(field(submitted: submitted, enabled: false, controller: controller)));
      await tester.tap(find.byType(TextField), warnIfMissed: false);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(submitted, isEmpty);
    });

    test('submit needs a single line', () {
      final bool on = DateTime.now().millisecondsSinceEpoch > 0;
      expect(() => AstrGlassTextField(label: 'Notes', maxLines: 3, onSubmitted: on ? (String _) {} : null), throwsAssertionError);
      expect(() => const AstrGlassTextField(label: 'Notes', maxLines: 3), returnsNormally);
    });
  });
}
