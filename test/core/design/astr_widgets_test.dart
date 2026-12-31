// The small public parts of the documented cards: AstrSpinner
// (`.app-spinner`, ring and `.is-logo`), AstrPill (`.app-zone-pill`,
// `.is-quiet`, `.is-compact`), AstrHeroRegion, AstrSkyBackground and AstrRatingBars (`.app-rating`), and the visibility card
// that is built from them. See website/content/components/visibility-card.mdx
// and spinner.mdx (D-11 accent ring, D-01 logo shape; the startup star is gone,
// the logo shape replaces it).
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../helpers/real_fonts.dart';

Widget _host(Widget child, {bool still = false, double textScale = 1}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: still,
                textScaler: TextScaler.linear(textScale)),
            child: Center(child: child),
          ),
        ),
      ),
    );

/// The bars of an [AstrRatingBars], left to right.
List<ShapeDecoration> _bars(WidgetTester tester, Finder rating) => tester
    .widgetList<Container>(
        find.descendant(of: rating, matching: find.byType(Container)))
    .map((Container c) => c.decoration! as ShapeDecoration)
    .toList();

int _lit(WidgetTester tester, Finder rating) => _bars(tester, rating)
    .where((ShapeDecoration d) => d.color == AstrRoles.accent)
    .length;

void main() {
  testWidgets('a pressable card squeezes and lights its edge without a glow; a plain one has no press (UAT 19, test 7)',
      (WidgetTester tester) async {
    int presses = 0;
    Widget host(VoidCallback? onPressed) => MaterialApp(
        home: Scaffold(body: Center(child: AstrMoonCard(angle: 135, illumination: 0.85, onPressed: onPressed))));
    BoxDecoration surface() => tester
        .widget<Container>(find.descendant(of: find.byType(AstrMoonCard), matching: find.byWidgetPredicate((Widget w) =>
            w is Container && w.decoration is BoxDecoration && w.constraints?.minHeight == AstrSpace.f144 + AstrSpace.f21)))
        .decoration! as BoxDecoration;

    await tester.pumpWidget(host(null));
    expect(find.byType(AstrPressable), findsNothing);
    final BoxDecoration rest = surface();

    await tester.pumpWidget(host(() => presses++));
    expect(surface().border, rest.border);
    final TestGesture press = await tester.startGesture(tester.getCenter(find.byType(AstrMoonCard)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 0.97);
    expect(surface().border, isNot(rest.border));
    expect(surface().boxShadow, rest.boxShadow, reason: 'cards never glow');
    await press.up();
    await tester.pump(const Duration(seconds: 1));
    expect(presses, 1);
  });

  testWidgets('cloud info icon groups the message and separates Retry',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(SizedBox(
        width: AstrLayout.w610,
        child: AstrCloudBar(
            value: null,
            state: AstrCloudBarState.error,
            message: 'Weather unavailable',
            onRetry: () {}))));
    final Finder icon = find.byIcon(TablerIcons.infoCircle);
    expect(icon, findsOneWidget);
    expect(tester.getSize(icon), const Size.square(AstrSpace.f13));
    expect(
        tester.getTopLeft(find.text('Weather unavailable')).dx -
            tester.getTopRight(icon).dx,
        AstrSpace.f8);
    expect(
        tester.getTopLeft(find.text('Retry')).dx -
            tester.getTopRight(find.text('Weather unavailable')).dx,
        AstrSpace.f21);
    expect(
        find.bySemanticsLabel(RegExp('Information|info.circle')), findsNothing);
    semantics.dispose();
  });

  testWidgets('cloud Retry stays inline without adding row height',
      (WidgetTester tester) async {
    Future<Size> measure(AstrCloudBarState state, {VoidCallback? retry}) async {
      await tester.pumpWidget(_host(
          SizedBox(
              width: AstrLayout.w610,
              child: AstrCloudBar(
                  value: state == AstrCloudBarState.data ? 25 : null,
                  state: state,
                  message: 'Weather unavailable',
                  onRetry: retry)),
          still: true));
      return tester.getSize(find.byType(AstrCloudBar));
    }

    final Size data = await measure(AstrCloudBarState.data);
    expect(await measure(AstrCloudBarState.loading), data);
    expect(await measure(AstrCloudBarState.error, retry: () {}), data,
        reason: 'inline Retry must not enlarge the cloud bar');
    expect(
        tester.widget<Text>(find.text('Weather unavailable')).style!.color,
        AstrRoles.muted);
    expect(
        tester.widget<Text>(find.text('Retry')).style!.color, AstrRoles.text);
    // D-18: without a callback no Retry is drawn at all, and the bar stays the
    // data bar's size.
    expect(await measure(AstrCloudBarState.error), data,
        reason: 'a bar without Retry must keep the same geometry');
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.bySemanticsLabel('Retry'), findsNothing);
  });

  testWidgets('cloud error without a callback draws no Retry word or control',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(const SizedBox(
        width: AstrLayout.w610,
        child: AstrCloudBar(
            value: null,
            state: AstrCloudBarState.error,
            message: 'Weather unavailable'))));
    expect(find.textContaining('Retry'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Retry')), findsNothing);
    expect(find.byType(AstrPressable), findsNothing);
    expect(find.text('Weather unavailable'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('cloud loading remains labelled under Red Mode and large text',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (BuildContext context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2), disableAnimations: true),
        child: const RedModeOverlay(
            enabled: true,
            child: AstrCloudBar(value: null, state: AstrCloudBarState.loading)),
      ),
    ))));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
      'cloud loading uses the static shared spinner under reduced motion',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(
        const AstrCloudBar(value: 25, state: AstrCloudBarState.loading),
        still: true));
    expect(find.text('25%'), findsNothing);
    expect(find.byType(AstrSpinner), findsOneWidget);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(tester.getSize(find.byType(AstrSpinner)),
        const Size.square(AstrSpace.f13));
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  group('cloud bar fill timing', () {
    // The fill grows over step f55 on the arriving orbit curve (M-008, A-06).
    double fillWidth(WidgetTester tester) => tester
        .widget<FractionallySizedBox>(find.descendant(
            of: find.byType(AstrCloudBar),
            matching: find.byType(FractionallySizedBox)))
        .widthFactor!;

    testWidgets('grows over f55 on the orbit-out curve',
        (WidgetTester tester) async {
      await tester.pumpWidget(
          _host(const AstrCloudBar(value: 0)));
      expect(fillWidth(tester), 0);
      await tester.pumpWidget(
          _host(const AstrCloudBar(value: 80)));
      final TweenAnimationBuilder<double> builder =
          tester.widget<TweenAnimationBuilder<double>>(
              find.byType(TweenAnimationBuilder<double>));
      expect(builder.duration, AstrTime.f55);
      expect(builder.curve, AstrCurves.orbitOut);
      await tester.pump();
      await tester.pump(AstrTime.f55 ~/ 2);
      expect(fillWidth(tester),
          closeTo(0.8 * AstrCurves.orbitOut.transform(0.5), 0.01));
      await tester.pump(AstrTime.f55 ~/ 2);
      expect(fillWidth(tester), closeTo(0.8, 0.001));
    });

    testWidgets('reduced motion shows the final width at once',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const AstrCloudBar(value: 0),
          still: true));
      await tester.pumpWidget(_host(
          const AstrCloudBar(value: 80),
          still: true));
      final TweenAnimationBuilder<double> builder =
          tester.widget<TweenAnimationBuilder<double>>(
              find.byType(TweenAnimationBuilder<double>));
      expect(builder.duration, Duration.zero);
      await tester.pump();
      expect(fillWidth(tester), closeTo(0.8, 0.001));
    });
  });

  testWidgets('cloud failure retains a dimmed empty track and factual recovery',
      (WidgetTester tester) async {
    int retries = 0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(
        RedModeOverlay(
            enabled: true,
            child: AstrCloudBar(
                value: null,
                state: AstrCloudBarState.error,
                message: 'Weather request timed out',
                onRetry: () => retries++)),
        textScale: 2));
    expect(tester.takeException(), isNull);
    expect(find.text('!'), findsNothing);
    expect(find.text('Weather request timed out'), findsOneWidget);
    final Finder track = find.descendant(
        of: find.byType(AstrCloudBar),
        matching: find.byWidgetPredicate(
            (Widget w) => w is Opacity && w.opacity == Mag.m2));
    expect(track, findsOneWidget);
    expect(tester.getSize(track).height, AstrSpace.f8);
    expect(
        find.descendant(of: track, matching: find.byType(FractionallySizedBox)),
        findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  // `AstrCloudBar(compact: true)` mirrors `AppCloudBar` compact (the
  // `.app-cloudbar.is-compact` rules in app-ui.css). The test font draws every
  // glyph as a square of its size, so the real fit of the words is checked at
  // the wider widths, and the 233 column checks that nothing overflows.
  group('AstrCloudBar compact', () {
    // The card's f21 padding plus its f1 hairline edge.
    const double inset = AstrSpace.f21 + AstrSpace.f1;
    Widget bar({
      double width = AstrLayout.w233,
      AstrCloudBarState state = AstrCloudBarState.error,
      double? value,
      String? message,
      VoidCallback? onRetry,
      bool compact = true,
    }) =>
        SizedBox(
            width: width,
            child: AstrCloudBar(
                value: value,
                state: state,
                message: message,
                onRetry: onRetry,
                compact: compact));

    for (final double scale in <double>[1, 2]) {
      testWidgets(
          'in a 233 column at text scale ${scale.toInt()} it says Unavailable '
          'with no info glyph and Retry is an icon tile',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        int retries = 0;
        await tester.pumpWidget(_host(
            bar(message: 'Weather unavailable', onRetry: () => retries++),
            textScale: scale));
        expect(tester.takeException(), isNull);
        expect(find.text('Unavailable'), findsOneWidget);
        expect(find.text('Weather unavailable'), findsNothing);
        expect(find.byIcon(TablerIcons.infoCircle), findsNothing);
        expect(find.text('Retry'), findsNothing);
        final Finder tile = find.byType(AstrGlassTile);
        expect(tile, findsOneWidget);
        expect(tester.getSize(tile), const Size.square(AstrSpace.f34));
        expect(find.bySemanticsLabel('Retry'), findsOneWidget);
        expect(
            tester.getSemantics(find.bySemanticsLabel('Retry')),
            matchesSemantics(
                label: 'Retry',
                isButton: true,
                isEnabled: true,
                hasEnabledState: true,
                hasSelectedState: true,
                isFocusable: true,
                hasTapAction: true,
                hasFocusAction: true));
        // The tile stays inside the card, at its trailing content edge.
        final Rect card = tester.getRect(find.byType(AstrCloudBar));
        expect(tester.getRect(tile).right, card.right - inset);
        await tester.tap(tile);
        expect(retries, 1);
        semantics.dispose();
      });
    }

    testWidgets('the label and the group share one line, f3 then f5 apart',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(onRetry: () {})));
      expect(tester.takeException(), isNull);
      final Rect label = tester.getRect(find.text('Cloud Cover'));
      final Rect message = tester.getRect(find.text('Unavailable'));
      final Rect tile = tester.getRect(find.byType(AstrGlassTile));
      // The head is as tall as the tile and never wraps.
      expect(label.center.dy, closeTo(tile.center.dy, 0.5));
      expect(message.center.dy, closeTo(tile.center.dy, 0.5));
      expect(message.left - label.right, AstrSpace.f3);
      expect(tile.left - message.right, AstrSpace.f5);
      // The head is the tile's height: f13 above it, the f8 gap, then the track.
      final Rect card = tester.getRect(find.byType(AstrCloudBar));
      expect(tile.top - card.top, AstrSpace.f1 + AstrSpace.f13);
      final Rect track = tester.getRect(find
          .descendant(
              of: find.byType(AstrCloudBar),
              matching: find.byWidgetPredicate(
                  (Widget w) => w is Opacity && w.opacity == Mag.m2))
          .first);
      expect(track.top - tile.bottom, AstrSpace.f8);
    });

    testWidgets('with room to spare the group sits at the trailing edge',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(width: AstrLayout.w610, onRetry: () {})));
      final Rect card = tester.getRect(find.byType(AstrCloudBar));
      final Rect label = tester.getRect(find.text('Cloud Cover'));
      final Rect tile = tester.getRect(find.byType(AstrGlassTile));
      expect(label.left, card.left + inset);
      expect(tile.right, card.right - inset);
      expect(tester.getRect(find.text('Unavailable')).right + AstrSpace.f5,
          tile.left);
      expect(label.center.dy, closeTo(tile.center.dy, 0.5));
    });

    testWidgets('without onRetry the message stands alone, nothing Retry-shaped',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(bar(width: AstrLayout.w610)));
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.byType(AstrGlassTile), findsNothing);
      expect(find.byType(AstrPressable), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Retry')), findsNothing);
      expect(find.byIcon(TablerIcons.infoCircle), findsNothing);
      final Rect card = tester.getRect(find.byType(AstrCloudBar));
      expect(tester.getRect(find.text('Unavailable')).right,
          card.right - inset);
      semantics.dispose();
    });

    testWidgets('a supplied message is ignored, however long',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(
          width: AstrLayout.w377,
          message: 'Weather request timed out, please try again later',
          onRetry: () {})));
      expect(tester.takeException(), isNull);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.textContaining('timed out'), findsNothing);
    });

    testWidgets('the unavailable track stays dimmed and empty',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(onRetry: () {})));
      final Finder track = find.descendant(
          of: find.byType(AstrCloudBar),
          matching: find.byWidgetPredicate(
              (Widget w) => w is Opacity && w.opacity == Mag.m2));
      expect(track, findsOneWidget);
      expect(
          find.descendant(of: track, matching: find.byType(FractionallySizedBox)),
          findsNothing);
    });

    testWidgets('a long supplied message still says Unavailable at 233 and 200%',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          bar(
              message: 'Weather request timed out, please try again later',
              onRetry: () {}),
          textScale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.textContaining('timed out'), findsNothing);
      // The tile keeps its size when the text gives way.
      expect(tester.getSize(find.byType(AstrGlassTile)),
          const Size.square(AstrSpace.f34));
    });

    testWidgets('without onRetry it fits at 200% text with no overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(), textScale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text('Unavailable'), findsOneWidget);
    });

    testWidgets('a tap at the edge of the tile still calls Retry',
        (WidgetTester tester) async {
      int retries = 0;
      await tester.pumpWidget(_host(bar(onRetry: () => retries++)));
      final Rect tile = tester.getRect(find.byType(AstrGlassTile));
      // The middle of each side, 2 inside it (the corners are rounded).
      await tester.tapAt(tile.centerLeft + const Offset(2, 0));
      await tester.tapAt(tile.bottomCenter - const Offset(0, 2));
      expect(retries, 2);
    });

    testWidgets('Retry is a named button and Unavailable is plain text',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(bar(onRetry: () {})));
      expect(find.bySemanticsLabel('Retry'), findsOneWidget);
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Retry'))
              .flagsCollection
              .isButton,
          isTrue);
      expect(find.bySemanticsLabel('Unavailable'), findsOneWidget);
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Unavailable'))
              .flagsCollection
              .isButton,
          isFalse);
      semantics.dispose();
    });

    testWidgets('it holds under the red overlay and a Retry press reaches the tile',
        (WidgetTester tester) async {
      int retries = 0;
      await tester.pumpWidget(_host(RedModeOverlay(
          enabled: true,
          child: bar(onRetry: () => retries++))));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(AstrGlassTile));
      expect(retries, 1);
    });

    testWidgets('compact changes nothing in the data and loading states',
        (WidgetTester tester) async {
      Future<Size> size(Widget w) async {
        await tester.pumpWidget(_host(w));
        return tester.getSize(find.byType(AstrCloudBar));
      }

      final Size data = await size(
          bar(state: AstrCloudBarState.data, value: 45, compact: false));
      expect(
          await size(bar(state: AstrCloudBarState.data, value: 45)), data);
      expect(find.text('45%'), findsOneWidget);
      final Size loading =
          await size(bar(state: AstrCloudBarState.loading, compact: false));
      expect(await size(bar(state: AstrCloudBarState.loading)), loading);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.byType(AstrGlassTile), findsNothing);
    });

    testWidgets('without compact the error is the ordinary bar, unchanged',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(bar(
          width: AstrLayout.w610,
          compact: false,
          message: 'Weather unavailable',
          onRetry: () {})));
      expect(find.text('Weather unavailable'), findsOneWidget);
      expect(find.byIcon(TablerIcons.infoCircle), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(AstrGlassTile), findsNothing);
      expect(find.text('Unavailable'), findsNothing);
    });
  });

  group('AstrSpinner', () {
    testWidgets('a 13 ring named Loading', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrSpinner()));
      expect(tester.getSize(find.byType(AstrSpinner)),
          const Size.square(AstrSpace.f13));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(AstrSpinner),
              matching: find.byType(RotationTransition)),
          findsOneWidget);
      semantics.dispose();
    });

    testWidgets('holds still under reduced motion',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrSpinner(), still: true));
      final Animation<double> turns = tester
          .widget<RotationTransition>(find.descendant(
              of: find.byType(AstrSpinner),
              matching: find.byType(RotationTransition)))
          .turns;
      expect(turns.value, 0);
      expect(tester.hasRunningAnimations, isFalse);
      // Nothing turns, so the frames settle.
      await tester.pumpAndSettle();
      expect(turns.value, 0);
    });

    testWidgets('the ring is the default, drawn in the accent with an f2 stroke',
        (WidgetTester tester) async {
      expect(const AstrSpinner().shape, AstrSpinnerShape.ring);
      await tester.pumpWidget(_host(const AstrSpinner()));
      final Finder spinner = find.byType(AstrSpinner);
      final RenderObject ring = tester.renderObject(find.descendant(
          of: spinner, matching: find.byType(CustomPaint)));
      // An open quarter on the right: 270 degrees of stroke, as the web's
      // ring with a transparent right border.
      expect(
          ring,
          paints
            ..arc(
                color: AstrRoles.accent,
                strokeWidth: AstrSpace.f2,
                style: PaintingStyle.stroke));
      expect(find.byType(Icon), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the ring turns once per f89 on a linear curve',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrSpinner()));
      final Animation<double> turns = tester
          .widget<RotationTransition>(find.descendant(
              of: find.byType(AstrSpinner),
              matching: find.byType(RotationTransition)))
          .turns;
      expect(turns.value, 0);
      await tester.pump(AstrTime.f89 ~/ 4);
      expect(turns.value, closeTo(0.25, 0.001));
      await tester.pump(AstrTime.f89 ~/ 2);
      expect(turns.value, closeTo(0.75, 0.001));
      // A uniform turn, one full turn per period, then it repeats.
      await tester.pump(AstrTime.f89 ~/ 4);
      expect(turns.value, closeTo(0, 0.001));
    });

    testWidgets('a turning ring stops when reduced motion is switched on',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrSpinner()));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(_host(const AstrSpinner(), still: true));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
    });

    group('logo shape', () {
      // The transparent mark the app ships (`/astr-mark.png` on the web); the
      // component takes it as a parameter, so a test hands it in.
      const AssetImage mark = AssetImage('assets/icons/astr/astr-mark.png');
      const double lift = AstrSpace.f13;
      final Finder spinner = find.byType(AstrSpinner);

      Widget logo() => const AstrSpinner(
          shape: AstrSpinnerShape.logo, logo: mark);

      /// The rise: the translation of the outer transform (up is negative).
      double rise(WidgetTester tester) => tester
          .widgetList<Transform>(
              find.descendant(of: spinner, matching: find.byType(Transform)))
          .firstWhere((Transform t) => t.transform.entry(3, 2) == 0)
          .transform
          .getTranslation()
          .y;

      /// The turn: the transform that carries the perspective.
      Matrix4 turn(WidgetTester tester) => tester
          .widgetList<Transform>(
              find.descendant(of: spinner, matching: find.byType(Transform)))
          .firstWhere((Transform t) => t.transform.entry(3, 2) != 0)
          .transform;

      // Angle of the turn about the vertical axis, read from the matrix
      // (cos on the diagonal, sin beside it).
      double angle(WidgetTester tester) {
        final Matrix4 m = turn(tester);
        return math.atan2(m.entry(0, 2), m.entry(0, 0));
      }

      testWidgets('draws the mark at AstrSize.mark, bare, named Loading',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.pumpWidget(_host(logo()));
        expect(tester.getSize(spinner), const Size.square(AstrSize.mark));
        final Image image = tester.widget<Image>(
            find.descendant(of: spinner, matching: find.byType(Image)));
        expect(image.image, mark);
        expect(tester.getSize(find.byType(Image)),
            const Size.square(AstrSize.mark));
        // No container: no clip, no decoration, no painted ring.
        for (final Type bare in <Type>[
          ClipRRect,
          ClipOval,
          ClipPath,
          DecoratedBox,
          Container,
          CustomPaint,
          Icon,
          RotationTransition
        ]) {
          expect(find.descendant(of: spinner, matching: find.byType(bare)),
              findsNothing,
              reason: '$bare');
        }
        expect(find.bySemanticsLabel('Loading'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('needs the mark image', (WidgetTester tester) async {
        AstrSpinner make(AstrSpinnerShape shape) => AstrSpinner(shape: shape);
        expect(() => make(AstrSpinnerShape.logo), throwsAssertionError);
        expect(make(AstrSpinnerShape.ring).logo, isNull);
      });

      testWidgets('is at rest at 0 ms, under a perspective of w233',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(logo()));
        expect(rise(tester), 0);
        expect(angle(tester), 0);
        expect(turn(tester).entry(3, 2), -1 / AstrLayout.w233);
      });

      testWidgets('rises f13 over f89 on the in-out orbit curve',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(logo()));
        // A mid sample against the curve, then the top at the end of f89.
        await tester.pump(AstrTime.f89 ~/ 2);
        expect(rise(tester),
            closeTo(-lift * AstrCurves.orbitInOut.transform(0.5), 0.01));
        await tester.pump(AstrTime.f89 ~/ 4);
        expect(rise(tester),
            closeTo(-lift * AstrCurves.orbitInOut.transform(0.75), 0.01));
        await tester.pump(AstrTime.f89 ~/ 4);
        expect(rise(tester), closeTo(-lift, 0.01));
        // The mark has not begun to turn.
        expect(angle(tester), 0);
      });

      testWidgets('settles back over the next f89', (WidgetTester tester) async {
        await tester.pumpWidget(_host(logo()));
        await tester.pump(AstrTime.f89);
        await tester.pump(AstrTime.f89 ~/ 2);
        expect(rise(tester),
            closeTo(-lift * (1 - AstrCurves.orbitInOut.transform(0.5)), 0.01));
        await tester.pump(AstrTime.f89 ~/ 2);
        expect(rise(tester), closeTo(0, 0.01));
        expect(angle(tester), 0);
      });

      testWidgets('then turns once about the vertical axis in f55',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(logo()));
        await tester.pump(AstrTime.times(AstrTime.f89, 2));
        expect(rise(tester), closeTo(0, 0.01));
        expect(angle(tester), closeTo(0, 0.001));
        // A quarter of f55 in, then half way: the in-out curve is at its middle
        // there, so the mark is half a turn round and back to front.
        await tester.pump(AstrTime.f55 ~/ 4);
        expect(angle(tester),
            closeTo(2 * math.pi * AstrCurves.orbitInOut.transform(0.25), 0.002));
        await tester.pump(AstrTime.f55 ~/ 4);
        // Half a turn is the angle's wrap point, so read its cosine.
        expect(math.cos(angle(tester)), closeTo(-1, 0.002));
        expect(turn(tester).entry(0, 0), closeTo(-1, 0.002));
        // The rise stays at rest while it turns.
        expect(rise(tester), closeTo(0, 0.01));
        // A turn about Y only: the vertical stays the vertical.
        expect(turn(tester).entry(1, 1), 1);
        expect(turn(tester).entry(1, 0), 0);
      });

      testWidgets('the cycle is f89 + f89 + f55 and repeats with no pause',
          (WidgetTester tester) async {
        expect(
            AstrTime.times(AstrTime.f89, 2) + AstrTime.f55,
            const Duration(milliseconds: 2088));
        await tester.pumpWidget(_host(logo()));
        await tester.pump(AstrTime.times(AstrTime.f89, 2) + AstrTime.f55);
        // The turn is complete and the cycle is back at its start.
        expect(rise(tester), closeTo(0, 0.01));
        expect(math.cos(angle(tester)), closeTo(1, 0.001));
        // It rises again at once.
        await tester.pump(AstrTime.f89);
        expect(rise(tester), closeTo(-lift, 0.01));
        expect(tester.hasRunningAnimations, isTrue);
      });

      testWidgets('is still, bare of motion, under reduced motion',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.pumpWidget(_host(logo(), still: true));
        expect(rise(tester), 0);
        expect(angle(tester), 0);
        expect(find.bySemanticsLabel('Loading'), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
        // Nothing moves, so the frames settle and the mark stays at rest.
        await tester.pumpAndSettle();
        await tester.pump(AstrTime.times(AstrTime.f89, 2));
        expect(rise(tester), 0);
        expect(angle(tester), 0);
        semantics.dispose();
      });

      testWidgets('stops when reduced motion is switched on',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(logo()));
        await tester.pump(AstrTime.f89 ~/ 2);
        expect(tester.hasRunningAnimations, isTrue);
        expect(rise(tester), isNot(0));
        await tester.pumpWidget(_host(logo(), still: true));
        expect(tester.hasRunningAnimations, isFalse);
        expect(rise(tester), 0);
        expect(angle(tester), 0);
        await tester.pumpAndSettle();
      });

      testWidgets('takes its period from the shape it has now',
          (WidgetTester tester) async {
        // A ring turns once per f89; changed to the logo it follows the
        // 2088 ms cycle, and back to the ring it turns once per f89 again.
        await tester.pumpWidget(_host(const AstrSpinner()));
        await tester.pump(AstrTime.f89 ~/ 2);
        await tester.pumpWidget(_host(logo()));
        await tester.pump();
        await tester.pump(AstrTime.f89);
        expect(rise(tester), closeTo(-lift, 0.01));
        await tester.pumpWidget(_host(const AstrSpinner()));
        await tester.pump();
        final Animation<double> turns = tester
            .widget<RotationTransition>(
                find.descendant(of: spinner, matching: find.byType(RotationTransition)))
            .turns;
        await tester.pump(AstrTime.f89 ~/ 4);
        expect(turns.value, closeTo(0.25, 0.001));
      });

      testWidgets('keeps its name under the red overlay',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.pumpWidget(_host(
            RedModeOverlay(enabled: true, child: logo()),
            still: true));
        expect(find.byType(ColorFiltered), findsOneWidget);
        expect(find.bySemanticsLabel('Loading'), findsOneWidget);
        semantics.dispose();
      });
    });
  });

  group('AstrPill', () {
    ShapeDecoration pillDecoration(WidgetTester tester, Finder pill) => tester
        .widget<Container>(
            find.descendant(of: pill, matching: find.byType(Container)))
        .decoration! as ShapeDecoration;

    testWidgets('known: the accent at Mag.m4 with accent ink text',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrPill('Zone 3')));
      final Finder pill = find.byType(AstrPill);
      final ShapeDecoration d = pillDecoration(tester, pill);
      expect(d.color, AstrRoles.accent.withValues(alpha: Mag.m4));
      expect((d.shape as StadiumBorder).side.color, AstrRoles.accent);
      final TextStyle style = tester.widget<Text>(find.text('Zone 3')).style!;
      expect(style.color, AstrRoles.accentInk);
      expect(style.fontWeight, FontWeight.w700);
      expect(find.bySemanticsLabel('Zone 3'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('quiet: the track fill, hairStrong edge, muted text',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrPill('No data', quiet: true)));
      final ShapeDecoration d = pillDecoration(tester, find.byType(AstrPill));
      expect(d.color, AstrRoles.track);
      expect((d.shape as StadiumBorder).side.color, AstrRoles.hairStrong);
      expect(tester.widget<Text>(find.text('No data')).style!.color,
          AstrRoles.muted);
      expect(find.bySemanticsLabel('No data'), findsOneWidget);
      semantics.dispose();
    });

    Container pillContainer(WidgetTester tester) => tester.widget<Container>(
        find.descendant(of: find.byType(AstrPill), matching: find.byType(Container)));

    testWidgets('info: the mark before the words, read as the words alone, wrapping at 200%',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrPill('Moonset unavailable today', quiet: true, info: true)));
      final Finder mark = find.descendant(of: find.byType(AstrPill), matching: find.byType(Icon));
      expect(tester.widget<Icon>(mark).icon, TablerIcons.infoCircle);
      expect(tester.widget<Icon>(mark).size, AstrSpace.f13);
      expect(tester.widget<Icon>(mark).color, AstrRoles.muted, reason: "the mark takes the text's colour");
      expect(tester.getTopRight(mark).dx, lessThan(tester.getTopLeft(find.text('Moonset unavailable today')).dx),
          reason: 'the mark comes first');
      expect(
          tester.getTopLeft(find.text('Moonset unavailable today')).dx - tester.getTopRight(mark).dx,
          closeTo(AstrSpace.f5, 0.01));
      expect(find.bySemanticsLabel('Moonset unavailable today'), findsOneWidget);
      expect(pillDecoration(tester, find.byType(AstrPill)).color, AstrRoles.track);
      final double oneLine = tester.getSize(find.byType(AstrPill)).height;
      await tester.pumpWidget(_host(
          const SizedBox(
              width: AstrSpace.f144,
              child: Center(child: AstrPill('Sunset and moonset unavailable on this date', quiet: true, info: true))),
          textScale: 2));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AstrPill)).height, greaterThan(oneLine * 2),
          reason: 'the words wrap and the pill grows rather than clipping');
      semantics.dispose();
    });

    testWidgets('compact is one micro line tall, the same as the label line, with no fixed height',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrPill('Zone 3', compact: true), still: true));
      final double micro = AstrText.micro.fontSize! * AstrText.micro.height!;
      final double label = AstrText.labelSm.fontSize! * AstrText.labelSm.height!;
      expect(tester.getSize(find.byType(AstrPill)).height, closeTo(micro, 0.01));
      expect(tester.getSize(find.byType(AstrPill)).height, closeTo(label, 0.01));
      // The pill is as tall as its text line: nothing sets the height.
      expect(pillContainer(tester).constraints, isNull);
      expect(pillContainer(tester).alignment, isNull);
      expect(pillContainer(tester).padding,
          const EdgeInsets.symmetric(horizontal: AstrSpace.f5));
      expect(tester.getSize(find.byType(AstrPill)).height,
          tester.getSize(find.text('Zone 3')).height);
    });

    testWidgets('compact keeps the micro text step, bold, with no height override',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrPill('Zone 3', compact: true), still: true));
      final TextStyle style = tester.widget<Text>(find.text('Zone 3')).style!;
      expect(style.height, AstrText.micro.height);
      expect(style.fontSize, AstrText.micro.fontSize);
      expect(style.fontWeight, FontWeight.w700);
      expect(style.color, AstrRoles.accentInk);
    });

    testWidgets('compact draws its hairline outside, known and quiet, and keeps the colours',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrPill('Zone 3', compact: true)));
      ShapeDecoration d = pillDecoration(tester, find.byType(AstrPill));
      expect((d.shape as StadiumBorder).side.strokeAlign, BorderSide.strokeAlignOutside);
      expect((d.shape as StadiumBorder).side.color, AstrRoles.accent);
      expect(d.color, AstrRoles.accent.withValues(alpha: Mag.m4));
      await tester.pumpWidget(_host(const AstrPill('No data', quiet: true, compact: true)));
      d = pillDecoration(tester, find.byType(AstrPill));
      expect((d.shape as StadiumBorder).side.strokeAlign, BorderSide.strokeAlignOutside);
      expect((d.shape as StadiumBorder).side.color, AstrRoles.hairStrong);
      expect(d.color, AstrRoles.track);
    });

    testWidgets('the regular pill keeps its f8 by f3 padding and its inside stroke',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrPill('Zone 3'), still: true));
      expect(pillContainer(tester).padding,
          const EdgeInsets.symmetric(horizontal: AstrSpace.f8, vertical: AstrSpace.f3));
      expect((pillDecoration(tester, find.byType(AstrPill)).shape as StadiumBorder).side.strokeAlign,
          BorderSide.strokeAlignInside);
      final double line = AstrText.micro.fontSize! * AstrText.micro.height!;
      // The inside stroke is taken from the box, so the regular pill is taller by the padding and the hairline.
      expect(tester.getSize(find.byType(AstrPill)).height,
          closeTo(line + 2 * AstrSpace.f3 + 2 * AstrSize.hairline, 0.01));
    });
  });

  group('AstrRatingBars', () {
    Widget bars(int lit) =>
        SizedBox(width: AstrSpace.f144, child: AstrRatingBars(lit: lit));

    testWidgets('five bars, three lit, read as 3 of 5',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(bars(3)));
      final Finder rating = find.byType(AstrRatingBars);
      final List<ShapeDecoration> all = _bars(tester, rating);
      expect(all, hasLength(5));
      expect(_lit(tester, rating), 3);
      expect(all.first.shadows, AstrRoles.glow);
      expect(all.last.color, AstrRoles.track);
      expect(all.last.shadows, isNull);
      expect(find.bySemanticsLabel('3 of 5'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('lit 0 lights none', (WidgetTester tester) async {
      await tester.pumpWidget(_host(bars(0)));
      expect(_lit(tester, find.byType(AstrRatingBars)), 0);
    });

    testWidgets('bars are f5 tall', (WidgetTester tester) async {
      await tester.pumpWidget(_host(bars(5)));
      final Finder bar = find
          .descendant(
              of: find.byType(AstrRatingBars), matching: find.byType(Container))
          .first;
      expect(tester.getSize(bar).height, AstrSpace.f5);
    });

    test('lit outside 0 to count is rejected', () {
      expect(() => AstrRatingBars(lit: 6), throwsAssertionError);
      expect(() => AstrRatingBars(lit: -1), throwsAssertionError);
    });
  });

  group('AstrVisibilityCard', () {
    testWidgets('zone 1 lights five bars, zone 9 lights one',
        (WidgetTester tester) async {
      await tester
          .pumpWidget(_host(const AstrVisibilityCard(zone: 1, mpsas: 21.9)));
      expect(_lit(tester, find.byType(AstrRatingBars)), 5);
      expect(find.widgetWithText(AstrPill, 'Zone 1'), findsOneWidget);

      await tester
          .pumpWidget(_host(const AstrVisibilityCard(zone: 9, mpsas: 17.2)));
      expect(_lit(tester, find.byType(AstrRatingBars)), 1);
      expect(find.widgetWithText(AstrPill, 'Zone 9'), findsOneWidget);
    });

    testWidgets('unavailable shows a quiet No data pill and no lit bars',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrVisibilityCard(
          zone: 3, mpsas: 0, state: AstrDataState.unavailable)));
      expect(tester.widget<AstrPill>(find.byType(AstrPill)).quiet, isTrue);
      expect(find.text('No data'), findsOneWidget);
      expect(_lit(tester, find.byType(AstrRatingBars)), 0);
    });

    testWidgets('loading shows the spinner in place of the pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrVisibilityCard(
          zone: 3, mpsas: 0, state: AstrDataState.loading)));
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing);
      expect(_lit(tester, find.byType(AstrRatingBars)), 0);
    });
  });

  group('AstrSkyHero', () {
    Widget hero(AstrSkyHero child, {double scale = 1}) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: Scaffold(body: SingleChildScrollView(child: Center(child: child)))));

    testWidgets('a routine verdict shows no maintenance label', (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(title: 'Starry skies', cause: 'Limited by the moon')));
      expect(find.text('Starry skies'), findsOneWidget);
      expect(find.text('Stale'), findsNothing);
      expect(find.textContaining('Updated'), findsNothing);
      expect(AstrHeroState.values.map((AstrHeroState s) => s.name), isNot(contains('stale')));
    });

    testWidgets('Best time sits below the cause one type step lower, hidden when null, ignored outside data',
        (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(
          title: 'Starry skies', cause: 'Limited by the moon', bestTime: 'Best time: 21:00 - 02:00')));
      final Finder cause = find.text('Limited by the moon');
      final Finder best = find.text('Best time: 21:00 - 02:00');
      expect(best, findsOneWidget);
      expect(tester.getTopLeft(best).dy, greaterThan(tester.getTopLeft(cause).dy));
      // Step -1 (13), muted: leading and tracking come with the step, none set by hand.
      final TextStyle? bestStyle = tester.widget<Text>(best).style;
      expect(bestStyle, AstrText.labelMd.copyWith(color: AstrRoles.muted));
      expect(bestStyle!.fontSize, AstrType.sNeg1);
      expect(bestStyle.height, AstrText.labelMd.height);
      expect(bestStyle.letterSpacing, AstrText.labelMd.letterSpacing);
      // The cause stays at step 0 (16), muted: larger than the Best time line.
      final TextStyle? causeStyle = tester.widget<Text>(cause).style;
      expect(causeStyle, AstrText.heading.copyWith(color: AstrRoles.muted));
      expect(causeStyle!.fontSize, AstrType.s0);
      expect(causeStyle.fontSize, greaterThan(bestStyle.fontSize!));
      await tester.pumpWidget(hero(const AstrSkyHero(title: 'Starry skies', cause: 'Limited by the moon')));
      expect(find.textContaining('Best time'), findsNothing);
      for (final AstrHeroState s in <AstrHeroState>[AstrHeroState.loading, AstrHeroState.unavailable, AstrHeroState.noNight]) {
        await tester.pumpWidget(hero(AstrSkyHero(state: s, bestTime: 'Best time: 21:00 - 02:00')));
        expect(find.textContaining('Best time'), findsNothing, reason: s.name);
      }
    });

    testWidgets('a material context disclosure stays beside the verdict', (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(
          title: 'Starry skies', cause: 'Limited by the moon', note: 'Previous location: Keswick')));
      expect(find.text('Previous location: Keswick'), findsOneWidget);
    });

    testWidgets('zero, one or many limitations stay local, one line each, with no Retry unless offered',
        (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(state: AstrHeroState.unavailable,
          note: 'Weather unavailable')));
      expect(find.text('No verdict'), findsOneWidget);
      expect(find.text('Weather unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      await tester.pumpWidget(hero(const AstrSkyHero(state: AstrHeroState.unavailable,
          notes: <String>['Weather unavailable for this time', 'Light-pollution information is unavailable for this place.'])));
      expect(find.text('Weather unavailable for this time'), findsOneWidget);
      expect(find.text('Light-pollution information is unavailable for this place.'), findsOneWidget);
    });

    testWidgets('Retry runs once; while it runs the hero is exactly its Loading variant', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int presses = 0;
      await tester.pumpWidget(hero(AstrSkyHero(state: AstrHeroState.unavailable,
          note: 'Weather unavailable for this time', onRetry: () => presses++)));
      await tester.tap(find.text('Retry'));
      expect(presses, 1);
      await tester.pumpWidget(hero(AstrSkyHero(state: AstrHeroState.unavailable,
          note: 'Weather unavailable for this time', onRetry: () => presses++, retryBusy: true)));
      expect(find.byType(AstrSpinner), findsOneWidget, reason: 'the Loading variant');
      expect(find.text('Reading the sky'), findsOneWidget);
      expect(find.text('Retry'), findsNothing, reason: 'nothing to press twice');
      expect(find.text('No verdict'), findsNothing);
      expect(find.text('Weather unavailable for this time'), findsNothing);
      expect(presses, 1);
      semantics.dispose();
    });

    testWidgets('long explanations reflow at 200% text without clipping', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(hero(
          AstrSkyHero(state: AstrHeroState.unavailable, onRetry: () {}, notes: const <String>[
            'Observing guidance is unavailable without weather data.',
            'Light-pollution information is unavailable for this place.',
          ]),
          scale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text('Observing guidance is unavailable without weather data.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('AstrTimeCell states (conditions-card.mdx)', () {
    testWidgets('data shows the time, and a missing event reads --:--', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const Row(children: <Widget>[
        Expanded(child: AstrTimeCell(label: 'SUNRISE', time: '06:12')),
        Expanded(child: AstrTimeCell(label: 'MOONRISE')),
      ])));
      expect(find.text('06:12'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
    });

    testWidgets('loading shows the shared spinner, never a time or --:--', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrTimeCell(label: 'SUNSET', time: '18:47', state: AstrDataState.loading)));
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('18:47'), findsNothing);
      expect(find.text('--:--'), findsNothing);
      expect(find.text('SUNSET'), findsOneWidget);
    });

    testWidgets('the unavailable state says Unavailable, for a screen with no note yet', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrTimeCell(label: 'MOONSET', state: AstrDataState.unavailable)));
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
    });

    testWidgets('a confirmed answer shows --:-- and is heard, never drawn', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const Row(children: <Widget>[
        Expanded(child: AstrTimeCell(label: 'MOONRISE', time: '21:30')),
        Expanded(child: AstrTimeCell(label: 'MOONSET', spoken: 'No set today')),
      ])));
      expect(find.text('No set today'), findsNothing, reason: 'nothing but a time or --:-- in a cell');
      expect(find.text('--:--'), findsOneWidget);
      expect(tester.widget<Text>(find.text('--:--')).style, AstrText.labelMd);
      expect(find.bySemanticsLabel('MOONSET\nNo set today'), findsOneWidget);
      expect(find.text('Unavailable'), findsNothing);
      semantics.dispose();
    });

    testWidgets('the label and its outcome are one semantics node; --:-- is heard as Unavailable',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(Row(children: <Widget>[
        Expanded(child: AstrTimeCell.value(label: 'SUNRISE', value: const AstrTimeValue.time('07:41'))),
        Expanded(child: AstrTimeCell.value(label: 'SUNSET', value: const AstrTimeValue.none())),
        const Expanded(child: AstrTimeCell(label: 'MOONSET', state: AstrDataState.loading)),
      ])));
      expect(find.bySemanticsLabel('SUNRISE\n07:41'), findsOneWidget);
      expect(find.bySemanticsLabel('SUNSET\nUnavailable'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget, reason: 'the cell itself shows the dashes');
      expect(find.bySemanticsLabel('MOONSET\nLoading'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a cell with no time shows --:--, and the note under the cells says why',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
        child: AstrConditionsCard(
          title: 'Tonight',
          subtitle: '8 dark hours, moon down',
          cloud: 12,
          sunrise: AstrTimeValue.time('07:41'),
          sunset: AstrTimeValue.none(),
          moonrise: AstrTimeValue.time('21:30'),
          timesNote: 'Sunset and moonset unavailable today',
        ),
      )));
      expect(find.text('07:41'), findsOneWidget);
      expect(find.text('21:30'), findsOneWidget);
      expect(find.text('--:--'), findsNWidgets(2), reason: 'a cell given no value has no time either');
      expect(find.text('Unavailable'), findsNothing, reason: 'no reason inside a cell');
      final Finder note = find.byType(AstrPill);
      expect(note, findsOneWidget);
      final AstrPill pill = tester.widget<AstrPill>(note);
      expect(pill.info && pill.quiet, isTrue);
      expect(pill.text, 'Sunset and moonset unavailable today');
      final Rect row = tester.getRect(find.ancestor(of: find.text('SUNRISE'), matching: find.byType(IntrinsicHeight)));
      expect(tester.getTopLeft(note).dy, greaterThanOrEqualTo(row.bottom + AstrSpace.f13 - 0.01),
          reason: 'the note sits under the cells, one card gap below');
      expect(tester.getCenter(note).dx, closeTo(row.center.dx, 0.01), reason: 'centred under the cells');
    });

    testWidgets('no note while the times load', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
        child: AstrConditionsCard(
            title: 'Tonight', subtitle: 'Reading the sky', cloud: 12,
            timesState: AstrDataState.loading, timesNote: 'Sunset unavailable today'),
      )));
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('with no time at all the four cells stay, each --:--, with the one note under them',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
        child: AstrConditionsCard(
          title: 'Selected night',
          subtitle: '8 dark hours, moon down',
          cloud: null,
          cloudState: AstrCloudBarState.error,
          cloudMessage: 'Weather unavailable',
          timesNote: 'Rise and set times unavailable today',
        ),
      )));
      expect(find.byType(AstrTimeCell), findsNWidgets(4), reason: 'never a status block in place of the cells');
      expect(find.text('--:--'), findsNWidgets(4));
      expect(find.byType(AstrStatus), findsNothing);
      expect(tester.widget<AstrPill>(find.byType(AstrPill)).text, 'Rise and set times unavailable today');
    });

    testWidgets('answers and a long note reflow at 200% without words in the cells',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const SizedBox(
            width: AstrLayout.w377,
            child: SingleChildScrollView(
              child: AstrConditionsCard(
                title: 'Tonight',
                subtitle: '8 dark hours, moon down',
                cloud: 12,
                sunrise: AstrTimeValue.none('Stays above the horizon'),
                sunset: AstrTimeValue.none('Stays above the horizon'),
                moonrise: AstrTimeValue.time('21:30'),
                moonset: AstrTimeValue.none('No set on this date'),
                timesNote: "The Sun stays up all day on this date · The Moon doesn't set on this date",
              ),
            ),
          ),
          textScale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text('No set on this date'), findsNothing);
      expect(find.text('Stays above the horizon'), findsNothing);
      expect(find.text('--:--'), findsNWidgets(3));
      final List<double> heights = <double>[
        for (final Element e in find.byType(AstrTimeCell).evaluate()) tester.getSize(find.byWidget(e.widget)).height
      ];
      expect(heights.toSet(), hasLength(1), reason: 'the cells share the tallest height');
      expect(heights.first, greaterThanOrEqualTo(AstrSpace.f55), reason: 'cells keep their height and never clip');
      final double line = AstrText.micro.fontSize! * 2 * AstrText.micro.height!;
      expect(tester.getSize(find.byType(AstrPill)).height, greaterThan(line * 1.5),
          reason: 'the one pill wraps and grows at 200%');
    });

    testWidgets('a Retry sits beside the note, centred with it, and wraps under it at 200% text',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int presses = 0;
      Widget card({bool busy = false, String note = 'Failed'}) => SizedBox(
            width: AstrLayout.w377,
            child: SingleChildScrollView(
              child: AstrConditionsCard(
                title: 'Tonight',
                subtitle: '8 dark hours, moon down',
                cloud: 12,
                timesNote: note,
                onTimesRetry: () => presses++,
                timesRetryBusy: busy,
              ),
            ),
          );
      await tester.pumpWidget(_host(card()));
      final Finder retry = find.byType(AstrBusyAction);
      expect(retry, findsOneWidget);
      expect(find.descendant(of: find.byType(AstrTimeCell), matching: find.text('Retry')), findsNothing);
      Rect pill = tester.getRect(find.byType(AstrPill));
      Rect action = tester.getRect(retry);
      expect(action.left - pill.right, closeTo(AstrSpace.f13, 0.01), reason: 'beside the pill, one card gap away');
      expect(action.center.dy, closeTo(pill.center.dy, 0.01), reason: 'on the same line, centred');
      final Rect row = tester.getRect(find.ancestor(of: find.text('SUNRISE'), matching: find.byType(IntrinsicHeight)));
      expect((pill.left + action.right) / 2, closeTo(row.center.dx, 0.01), reason: 'the pair is centred under the cells');
      await tester.tap(retry);
      expect(presses, 1);

      // While it runs the times are exactly their Loading variant.
      await tester.pumpWidget(_host(card(busy: true)));
      expect(find.byType(AstrSpinner), findsNWidgets(4), reason: 'the spinner in every cell');
      expect(find.byType(AstrPill), findsNothing, reason: 'no note while loading');
      expect(retry, findsNothing, reason: 'nothing to press twice');
      await tester.pumpWidget(_host(card()));

      await tester.pumpWidget(_host(card(note: 'Rise and set times unavailable today'), textScale: 2));
      expect(tester.takeException(), isNull);
      pill = tester.getRect(find.byType(AstrPill));
      action = tester.getRect(retry);
      expect(action.top - pill.bottom, closeTo(AstrSpace.f13, 0.01), reason: 'wraps under the pill, one card gap below');
      expect(action.center.dx, closeTo(pill.center.dx, 0.01), reason: 'still centred');
      semantics.dispose();
    });

    testWidgets('no Retry without a callback, and none while the times load', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
        child: AstrConditionsCard(
            title: 'Tonight', subtitle: '8 dark hours, moon down', cloud: 12,
            timesNote: 'Rise and set times not supported for this date'),
      )));
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(find.textContaining('Retry'), findsNothing);
      await tester.pumpWidget(_host(SingleChildScrollView(
        child: AstrConditionsCard(
            title: 'Tonight', subtitle: 'Reading the sky', cloud: 12,
            timesState: AstrDataState.loading, timesNote: 'Failed', onTimesRetry: () {}),
      )));
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'the Retry goes with the note');
    });

    testWidgets('the conditions card passes one times state to all four cells, and they fit at 200% text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const SingleChildScrollView(
            child: AstrConditionsCard(
                title: 'Tonight', subtitle: 'Reading the sky', cloud: null,
                cloudState: AstrCloudBarState.loading, timesState: AstrDataState.loading),
          ),
          textScale: 2));
      expect(find.byType(AstrSpinner), findsNWidgets(5));
      expect(find.text('--:--'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('AstrEventTimes (conditions-card.mdx, alone in a sheet)', () {
    testWidgets('the four cells keep a known time beside --:--, with one note and a Retry beside it',
        (WidgetTester tester) async {
      // The real faces: in the default test font MOONRISE is about 80 wide, so
      // this 377 row would stand in two rows, which the phone's row does not.
      await loadRealFonts(tester);
      int presses = 0;
      Widget times({bool busy = false, AstrDataState state = AstrDataState.data}) => SizedBox(
            width: AstrLayout.w377,
            child: AstrEventTimes(
              state: state,
              sunrise: const AstrTimeValue.time('06:12'),
              sunset: const AstrTimeValue.time('18:47'),
              moonrise: const AstrTimeValue.time('21:30'),
              moonset: const AstrTimeValue.none('No set today'),
              note: "The Moon doesn't set today",
              onRetry: () => presses++,
              retryBusy: busy,
            ),
          );
      await tester.pumpWidget(_host(times()));
      expect(find.byType(AstrTimeCell), findsNWidgets(4));
      expect(find.text('21:30'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
      expect(find.text('No set today'), findsNothing, reason: 'the answer is heard, not drawn');
      expect(tester.widget<AstrPill>(find.byType(AstrPill)).info, isTrue);
      final Rect cells = tester.getRect(find.byType(IntrinsicHeight));
      final Rect row = tester.getRect(find.byType(Wrap));
      final Rect pill = tester.getRect(find.byType(AstrPill));
      expect(row.top - cells.bottom, closeTo(AstrSpace.f13, 0.01), reason: 'one card gap under the cells');
      // The Retry is the small replay tile (34) in its full hit target (55).
      expect(tester.getSize(find.byType(AstrBusyAction)), const Size(AstrSize.touchTarget, AstrSize.touchTarget));
      expect(tester.getSize(find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.label == 'Retry')), const Size(AstrSpace.f34, AstrSpace.f34));
      expect(tester.widget<AstrGlassTile>(find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.label == 'Retry')).tone, AstrTone.spaceGrey);
      expect(find.text('Retry'), findsNothing, reason: 'an icon, not a text button');
      expect(pill.center.dy, closeTo(tester.getRect(find.byType(AstrBusyAction)).center.dy, 0.01), reason: 'on one line');
      await tester.tap(find.byType(AstrBusyAction));
      expect(presses, 1);

      await tester.pumpWidget(_host(times(busy: true)));
      expect(find.byType(AstrSpinner), findsNWidgets(4), reason: 'a running Retry is the Loading variant');
      expect(find.byType(AstrPill), findsNothing);
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'nothing to press twice');
      expect(presses, 1);

      await tester.pumpWidget(_host(times(state: AstrDataState.loading)));
      expect(find.byType(AstrSpinner), findsNWidgets(4));
      expect(find.byType(AstrPill), findsNothing, reason: 'no note while the times load');
      expect(find.byType(AstrBusyAction), findsNothing);
    });

    testWidgets('events draws other cells in their place, in order, with the same note and Retry (object-graph.mdx)',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(SizedBox(
        width: AstrLayout.w377,
        child: AstrEventTimes(
          events: const <AstrEventTime>[
            AstrEventTime('RISES', AstrTimeValue.time('21:04')),
            AstrEventTime('SETS', AstrTimeValue.none('No set today')),
          ],
          note: "Sirius doesn't set today",
          onRetry: () {},
        ),
      )));
      expect(tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).map((AstrTimeCell c) => c.label),
          <String>['RISES', 'SETS']);
      expect(find.text('SUNRISE'), findsNothing, reason: 'the four day cells are replaced');
      expect(find.text('21:04'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'SETS\s+No set today')), findsOneWidget);
      expect(tester.getRect(find.text('RISES')).left, lessThan(tester.getRect(find.text('SETS')).left));
      expect(tester.getSize(find.byType(AstrTimeCell).first).width,
          closeTo(tester.getSize(find.byType(AstrTimeCell).last).width, 0.01), reason: 'the cells share the row');
      expect(find.text("Sirius doesn't set today"), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the conditions card draws its times with it', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
        child: AstrConditionsCard(title: 'Tonight', subtitle: '8 dark hours, moon down', cloud: 12),
      )));
      expect(find.descendant(of: find.byType(AstrConditionsCard), matching: find.byType(AstrEventTimes)),
          findsOneWidget);
    });
  });

  group('AstrMoonCard loading and unavailable (moon-card.mdx)', () {
    /// The artwork in the moon slot.
    Image artwork(WidgetTester tester) => tester.widget<Image>(find.byType(Image));
    String asset(WidgetTester tester) => (artwork(tester).image as AssetImage).assetName;

    testWidgets('loading keeps the spinner and pulses a decorative waning crescent, and the pulse loops',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrMoonCard(angle: 0, state: AstrDataState.loading)));
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Loading')), findsOneWidget, reason: 'loading is announced once, by the spinner');
      expect(find.text('Loading…'), findsOneWidget, reason: "the words on the name's line");
      expect(tester.widget<Text>(find.text('Loading…')).style, AstrText.labelMd, reason: "the phase name's style");
      expect(asset(tester), 'assets/img/moon_waning_crescent.webp');
      expect(artwork(tester).excludeFromSemantics, isTrue, reason: 'the crescent is decoration');
      expect(find.byType(AstrPill), findsNothing);
      double opacity() => tester
          .widget<FadeTransition>(find.descendant(of: find.byType(AstrMoonPulse), matching: find.byType(FadeTransition)))
          .opacity
          .value;
      expect(opacity(), closeTo(Mag.m3, 1e-9), reason: 'it starts at Mag 3');
      await tester.pump(AstrTime.f144 ~/ 2);
      expect(opacity(), closeTo(Mag.m3 + (Mag.m1 - Mag.m3) * AstrCurves.orbitInOut.transform(0.5), 1e-3),
          reason: 'on the orbit in-out curve');
      await tester.pump(AstrTime.f144 ~/ 2);
      expect(opacity(), closeTo(Mag.m1, 1e-3), reason: 'Mag 1 after f144');
      await tester.pump(AstrTime.f144);
      expect(opacity(), closeTo(Mag.m3, 1e-3), reason: 'back to Mag 3 after another f144');
      await tester.pump(AstrTime.f144);
      expect(opacity(), closeTo(Mag.m1, 1e-3), reason: 'and it keeps looping');
      semantics.dispose();
    });

    testWidgets('under reduced motion the crescent rests at Mag 2', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrMoonCard(angle: 0, state: AstrDataState.loading), still: true));
      final Finder pulse = find.byType(AstrMoonPulse);
      expect(find.descendant(of: pulse, matching: find.byType(FadeTransition)), findsNothing);
      expect(tester.widget<Opacity>(find.descendant(of: pulse, matching: find.byType(Opacity))).opacity, Mag.m2);
      await tester.pump(AstrTime.f144);
      expect(tester.widget<Opacity>(find.descendant(of: pulse, matching: find.byType(Opacity))).opacity, Mag.m2,
          reason: 'still');
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'nothing is animating');
    });

    testWidgets('unavailable dims the new moon to the disabled role, keeps --% and puts the pill in place of the name',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrMoonCard(
          angle: 0,
          state: AstrDataState.unavailable,
          note: 'Not supported',
          spoken: 'Moon phase not supported for this date')));
      expect(find.text('MOON'), findsOneWidget);
      expect(find.text('--%'), findsOneWidget);
      expect(find.bySemanticsLabel('Illumination unavailable'), findsOneWidget);
      expect(asset(tester), 'assets/img/moon_new.webp');
      expect(artwork(tester).excludeFromSemantics, isTrue);
      expect(tester.widget<Opacity>(find.ancestor(of: find.byType(Image), matching: find.byType(Opacity))).opacity,
          Mag.m2);
      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect((pill.text, pill.quiet, pill.info), ('Not supported', true, true));
      expect(find.bySemanticsLabel('Moon phase not supported for this date'), findsOneWidget, reason: 'heard in full');
      expect(find.text('Unavailable'), findsNothing, reason: 'no status word');
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'no Retry without a callback');
      await tester.pumpWidget(_host(const AstrMoonCard(angle: 0, state: AstrDataState.unavailable)));
      expect(tester.widget<AstrPill>(find.byType(AstrPill)).text, 'Not available');
      expect(find.bySemanticsLabel('Moon phase not available'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the stand-in moons sit where the moon does, and the pill where the name does',
        (WidgetTester tester) async {
      Future<(Rect, Rect)> slots(AstrDataState state) async {
        // A one-line name, as Satoshi sets every phase name at this size.
        await tester.pumpWidget(_host(AstrMoonCard(angle: 0, illumination: 0, state: state)));
        final Rect card = tester.getRect(find.byType(AstrMoonCard));
        final Rect moon = tester.getRect(find.byType(Image)).shift(-card.topLeft);
        final Finder below = switch (state) {
          AstrDataState.unavailable => find.byType(AstrPill),
          AstrDataState.loading => find.text('Loading…'),
          _ => find.text('New Moon'),
        };
        return (moon, below.evaluate().isEmpty ? Rect.zero : tester.getRect(below).shift(-card.topLeft));
      }

      final (Rect moon, Rect name) = await slots(AstrDataState.data);
      final (Rect crescent, Rect words) = await slots(AstrDataState.loading);
      expect(crescent, moon, reason: 'the crescent in the moon slot');
      expect(words.center.dy, closeTo(name.center.dy, 0.01), reason: "Loading… on the name's line");
      expect(words.center.dx, closeTo(name.center.dx, 0.01));
      final (Rect dim, Rect pill) = await slots(AstrDataState.unavailable);
      expect(dim, moon, reason: 'the new moon in the moon slot');
      expect(pill.center.dx, closeTo(name.center.dx, 0.01), reason: 'the pill in the name slot');
      expect(pill.center.dy, closeTo(name.center.dy, 0.01), reason: "centred on the name's line");
      expect(tester.takeException(), isNull);
    });

    testWidgets('a Retry sits on the dimmed moon; while it runs the card is its Loading variant', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int presses = 0;
      Widget card({bool busy = false}) =>
          AstrMoonCard(angle: 0, state: AstrDataState.unavailable, onRetry: () => presses++, retryBusy: busy);
      await tester.pumpWidget(_host(card()));
      final Rect moon = tester.getRect(find.byType(Image));
      final Rect action = tester.getRect(find.byType(AstrBusyAction));
      expect(action.center.dx, closeTo(moon.center.dx, 0.01));
      expect(action.center.dy, closeTo(moon.center.dy, 0.01));
      expect(action.overlaps(tester.getRect(find.byType(AstrPill))), isFalse);
      await tester.tap(find.byType(AstrBusyAction));
      expect(presses, 1);
      await tester.pumpWidget(_host(card(busy: true)));
      expect(find.byType(AstrSpinner), findsOneWidget, reason: 'the Loading variant');
      expect(find.byType(AstrMoonPulse), findsOneWidget, reason: 'the pulsing crescent');
      expect(find.text('Loading…'), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing, reason: 'no pill while loading');
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'nothing to press twice');
      expect(presses, 1);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('data draws no pill and no placeholder', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrMoonCard(angle: 135, illumination: 0.85)));
      expect(find.byType(AstrPill), findsNothing);
      expect(find.text('--%'), findsNothing);
      expect(find.byType(AstrMoonPulse), findsNothing);
    });
  });

  group('AstrBusyAction', () {
    testWidgets('draws at least AstrSpace.f89 wide, centred, and still grows at 200% text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrBusyAction(label: 'OK', onPressed: () {})));
      final Finder button = find.byType(AstrGlassButton);
      expect(tester.getSize(button).width, greaterThanOrEqualTo(AstrSpace.f89));
      // A short label would be narrower than f89 without the minimum (the test font is wide).
      // The label is centred in the wider button, not left aligned.
      final double leftGap = tester.getTopLeft(find.text('OK')).dx - tester.getTopLeft(button).dx;
      final double rightGap = tester.getTopRight(button).dx - tester.getTopRight(find.text('OK')).dx;
      expect(leftGap, closeTo(rightGap, 0.01));
      final double normal = tester.getSize(button).width;
      await tester.pumpWidget(_host(AstrBusyAction(label: 'OK', onPressed: () {}), textScale: 2));
      expect(tester.getSize(find.byType(AstrGlassButton)).width, greaterThanOrEqualTo(normal));
      await tester.pumpWidget(_host(AstrBusyAction(label: 'Choose another place', onPressed: () {}), textScale: 2));
      expect(tester.getSize(find.byType(AstrGlassButton)).width, greaterThan(AstrSpace.f89));
    });
    testWidgets('a press calls back once, and the icon form is the small tile in a full hit target',
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrBusyAction(label: 'Retry', onPressed: () => presses++)));
      await tester.tap(find.text('Retry'));
      expect(presses, 1);
      expect(tester.getSize(find.byType(AstrGlassButton)).width, greaterThanOrEqualTo(AstrSpace.f89));
      await tester.pumpWidget(_host(AstrBusyAction(
          label: 'Retry', icon: TablerIcons.rotate, onPressed: () => presses++)));
      expect(find.text('Retry'), findsNothing, reason: 'an icon, named Retry');
      expect(tester.getSize(find.byType(AstrGlassTile)), const Size(AstrSpace.f34, AstrSpace.f34));
      expect(tester.getSize(find.byType(AstrBusyAction)), const Size(AstrSize.touchTarget, AstrSize.touchTarget));
      await tester.tap(find.byType(AstrBusyAction));
      expect(presses, 2);
    });
  });
  // G-10-10: the React bar keeps the message group and Retry at the trailing
  // edge (margin-inline-start auto); the Flutter bar must match it in every
  // case (cloud-bar.mdx, the trailing-edge contract).
  group('cloud bar trailing group (G-10-10)', () {
    // The track spans the card's content box, so its edges are the content edges.
    Finder track() => find.descendant(
        of: find.byType(AstrCloudBar),
        matching: find.byWidgetPredicate((Widget w) => w is Opacity && w.opacity == Mag.m2));

    Future<void> pumpBar(WidgetTester tester, double width,
        {VoidCallback? retry, double textScale = 1}) {
      return tester.pumpWidget(_host(
          SizedBox(
              width: width,
              child: AstrCloudBar(
                  value: null,
                  state: AstrCloudBarState.error,
                  message: 'Weather unavailable',
                  onRetry: retry)),
          still: true,
          textScale: textScale));
    }

    for (final (String name, double width, double scale) in <(String, double, double)>[
      ('beside the label (610)', AstrLayout.w610, 1),
      ('at a phone width (390)', 390, 1),
      ('wrapped in a narrow column (233)', AstrLayout.w233, 1),
      ('at 200 percent text (390)', 390, 2),
    ]) {
      testWidgets('Retry sits at the trailing content edge $name',
          (WidgetTester tester) async {
        await pumpBar(tester, width, retry: () {}, textScale: scale);
        expect(tester.takeException(), isNull);
        expect(tester.getTopRight(find.text('Retry')).dx,
            closeTo(tester.getTopRight(track()).dx, 0.01));
        // The label stays at the leading edge.
        expect(tester.getTopLeft(find.text('Cloud Cover')).dx,
            closeTo(tester.getTopLeft(track()).dx, 0.01));
        // The card content box is the card minus the f21 padding.
        expect(tester.getTopRight(track()).dx,
            closeTo(tester.getTopRight(find.byType(AstrCloudBar)).dx - AstrSpace.f21, 1.01));
      });

      testWidgets('without Retry the message alone is at the trailing content edge $name',
          (WidgetTester tester) async {
        await pumpBar(tester, width, textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Retry'), findsNothing);
        expect(tester.getTopRight(find.text('Weather unavailable')).dx,
            closeTo(tester.getTopRight(track()).dx, 0.01));
        expect(tester.getTopLeft(find.text('Cloud Cover')).dx,
            closeTo(tester.getTopLeft(track()).dx, 0.01));
      });
    }

    testWidgets('the group is beside the label when it fits and on its own line when it wraps',
        (WidgetTester tester) async {
      await pumpBar(tester, AstrLayout.w610, retry: () {});
      final double labelBottom = tester.getBottomLeft(find.text('Cloud Cover')).dy;
      expect(tester.getTopLeft(find.text('Retry')).dy, lessThan(labelBottom),
          reason: 'on one line with the label');
      await pumpBar(tester, AstrLayout.w233, retry: () {}, textScale: 2);
      final double wrappedLabelBottom = tester.getBottomLeft(find.text('Cloud Cover')).dy;
      expect(tester.getTopLeft(find.text('Retry')).dy, greaterThanOrEqualTo(wrappedLabelBottom),
          reason: 'wrapped below the label, still at the trailing edge');
    });

    testWidgets('the documented gaps and the track stay as they were when wrapped',
        (WidgetTester tester) async {
      await pumpBar(tester, AstrLayout.w233, retry: () {});
      final Finder icon = find.byIcon(TablerIcons.infoCircle);
      expect(tester.getSize(icon), const Size.square(AstrSpace.f13));
      expect(tester.getTopLeft(find.text('Weather unavailable')).dx - tester.getTopRight(icon).dx,
          AstrSpace.f8);
      expect(tester.getSize(track()).height, AstrSpace.f8);
      expect(tester.widget<Opacity>(track()).opacity, Mag.m2);
    });
  });

  // The hero region takes at least the golden minor share (38.2 percent, the
  // owner's decision of 2026-11-22) of the scrolling viewport and centres the
  // hero (layout.mdx, the golden section; sky-hero.mdx, Hero region).
  group('AstrHeroRegion', () {
    Future<void> pumpRegion(WidgetTester tester, double viewport, {double childHeight = 50}) {
      return tester.pumpWidget(_host(
          SingleChildScrollView(
              child: AstrHeroRegion(
                  viewportHeight: viewport,
                  child: SizedBox(width: 100, height: childHeight, key: const ValueKey<String>('hero')))),
          still: true));
    }

    testWidgets('is at least the golden minor share of the viewport and follows it',
        (WidgetTester tester) async {
      await pumpRegion(tester, 700);
      expect(tester.getSize(find.byType(AstrHeroRegion)).height,
          closeTo(700 * AstrLayout.minor, 0.01));
      await pumpRegion(tester, 500);
      expect(tester.getSize(find.byType(AstrHeroRegion)).height,
          closeTo(500 * AstrLayout.minor, 0.01));
      // Not the major share any more.
      expect(tester.getSize(find.byType(AstrHeroRegion)).height,
          lessThan(500 * AstrLayout.major));
    });

    testWidgets('centres its child in both directions', (WidgetTester tester) async {
      await pumpRegion(tester, 700);
      final Offset region = tester.getCenter(find.byType(AstrHeroRegion));
      final Offset hero = tester.getCenter(find.byKey(const ValueKey<String>('hero')));
      expect(hero.dx, closeTo(region.dx, 0.01));
      expect(hero.dy, closeTo(region.dy, 0.01));
    });

    testWidgets('grows past the share when the content is taller', (WidgetTester tester) async {
      await pumpRegion(tester, 700, childHeight: 800);
      expect(tester.getSize(find.byType(AstrHeroRegion)).height, 800);
    });
  });

  group('AstrSkyBackground', () {
    final Uint8List png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

    testWidgets('draws the picture at Mag.m5 over ink, under a wash of the accent at Mag.m4 fading to zero',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          SizedBox(
              width: AstrLayout.w377,
              height: AstrLayout.w377,
              child: AstrSkyBackground(image: MemoryImage(png))),
          still: true));
      final Finder background = find.byType(AstrSkyBackground);
      final Stack stack = tester.widget<Stack>(
          find.descendant(of: background, matching: find.byType(Stack)).first);
      expect(stack.children, hasLength(3));
      expect((stack.children[0] as ColoredBox).color, AstrRoles.ink);
      final Opacity picture = stack.children[1] as Opacity;
      expect(picture.opacity, Mag.m5);
      expect((picture.child! as Image).fit, BoxFit.cover);
      final LinearGradient wash =
          ((stack.children[2] as DecoratedBox).decoration as BoxDecoration).gradient! as LinearGradient;
      expect(wash.begin, Alignment.topCenter);
      expect(wash.end, Alignment.bottomCenter);
      expect(wash.colors, <Color>[
        AstrRoles.accent.withValues(alpha: Mag.m4),
        AstrRoles.accent.withValues(alpha: 0),
      ]);
    });
  });

  // UI-SPEC contract 1: the optional tone on AstrPill.
  group('AstrPill tone', () {
    ShapeDecoration pillDecoration(WidgetTester tester, Finder pill) => tester
        .widget<Container>(
            find.descendant(of: pill, matching: find.byType(Container)))
        .decoration! as ShapeDecoration;

    final Map<AstrTone, Color> palette50 = <AstrTone, Color>{
      AstrTone.auroraGreen: AstrColors.auroraGreen[50]!,
      AstrTone.sodiumAirglow: AstrColors.sodiumAirglow[50]!,
      AstrTone.oxygenAirglow: AstrColors.oxygenAirglow[50]!,
      AstrTone.spaceGrey: AstrColors.spaceGrey[50]!,
    };

    for (final AstrTone tone in palette50.keys) {
      testWidgets(
          '${tone.name}: the 400 stop as stroke, that stop at Mag.m4 as fill, palette 50 as words',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrPill('US AQI 42', tone: tone)));
        final ShapeDecoration d = pillDecoration(tester, find.byType(AstrPill));
        expect((d.shape as StadiumBorder).side.color, tone.color);
        expect(d.color, tone.color.withValues(alpha: Mag.m4));
        final TextStyle style =
            tester.widget<Text>(find.text('US AQI 42')).style!;
        expect(style.color, palette50[tone]);
        expect(style.fontWeight, FontWeight.w700);
      });
    }

    testWidgets(
        'quiet wins over a tone: the track fill, hairStrong edge and muted words',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrPill('US AQI --',
          quiet: true, tone: AstrTone.oxygenAirglow)));
      final ShapeDecoration d = pillDecoration(tester, find.byType(AstrPill));
      expect(d.color, AstrRoles.track);
      expect((d.shape as StadiumBorder).side.color, AstrRoles.hairStrong);
      expect(tester.widget<Text>(find.text('US AQI --')).style!.color,
          AstrRoles.muted);
    });

    testWidgets(
        'no tone and deepSpace look as before: the accent edge, accent fill and accent ink',
        (WidgetTester tester) async {
      for (final AstrTone? tone in <AstrTone?>[null, AstrTone.deepSpace]) {
        await tester.pumpWidget(_host(AstrPill('Zone 3', tone: tone)));
        final ShapeDecoration d = pillDecoration(tester, find.byType(AstrPill));
        expect(d.color, AstrRoles.accent.withValues(alpha: Mag.m4),
            reason: '$tone');
        expect((d.shape as StadiumBorder).side.color, AstrRoles.accent,
            reason: '$tone');
        expect(tester.widget<Text>(find.text('Zone 3')).style!.color,
            AstrRoles.accentInk,
            reason: '$tone');
      }
    });

    test('a tone the pill does not allow fails the assert', () {
      for (final AstrTone tone in <AstrTone>[AstrTone.auroraPink]) {
        expect(() => AstrPill('x', tone: tone), throwsAssertionError,
            reason: tone.name);
      }
    });

    testWidgets(
        'a toned pill stays one line and reads its spoken label, so meaning is in words',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrPill('US AQI 42',
          tone: AstrTone.auroraGreen, spoken: 'US AQI 42, Good')));
      final Text text = tester.widget<Text>(find.text('US AQI 42'));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(find.bySemanticsLabel('US AQI 42, Good'), findsOneWidget);
      semantics.dispose();
    });
  });

  // UI-SPEC contract 2: the AQI foot of the cloud bar.
  group('AstrCloudBar AQI foot', () {
    const double w233 = AstrLayout.w233;

    Widget bar({
      AstrCloudAqi? aqi,
      AstrCloudBarState state = AstrCloudBarState.data,
      VoidCallback? onRetry,
      String? message,
      bool compact = false,
      double width = AstrLayout.w377,
      double scale = 1,
    }) =>
        _host(
          // A bar's height comes from its content, as in a scrolling screen.
          SingleChildScrollView(
            child: SizedBox(
              width: width,
              child: AstrCloudBar(
                value: state == AstrCloudBarState.data ? 35 : null,
                state: state,
                onRetry: onRetry,
                message: message,
                compact: compact,
                aqi: aqi,
              ),
            ),
          ),
          still: true,
          textScale: scale,
        );

    final Finder retry = find.byType(AstrBusyAction);
    final Finder anyAqiBadge = find.byWidgetPredicate(
        (Widget w) => w is AstrPill && w.text.startsWith('US AQI'));

    testWidgets(
        'data Good 42: a toned badge, read as US AQI 42, Good, with no note and no Retry',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
          bar(aqi: const AstrCloudAqi(state: AstrDataState.data, value: 42)));
      final Finder badge = find.widgetWithText(AstrPill, 'US AQI 42');
      expect(badge, findsOneWidget);
      expect(tester.widget<AstrPill>(badge).tone, AstrTone.auroraGreen);
      expect(find.bySemanticsLabel('US AQI 42, Good'), findsOneWidget);
      expect(retry, findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      semantics.dispose();
    });

    testWidgets(
        'data Unhealthy 162: oxygen airglow, read as US AQI 162, Unhealthy',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
          bar(aqi: const AstrCloudAqi(state: AstrDataState.data, value: 162)));
      expect(
          tester
              .widget<AstrPill>(find.widgetWithText(AstrPill, 'US AQI 162'))
              .tone,
          AstrTone.oxygenAirglow);
      expect(find.bySemanticsLabel('US AQI 162, Unhealthy'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
        'stale keeps the value and its words, and draws the note in an info pill',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(
              state: AstrDataState.stale,
              value: 42,
              note: 'Air quality is 13 h old')));
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsOneWidget);
      expect(find.bySemanticsLabel('US AQI 42, Good'), findsOneWidget);
      final Finder note =
          find.widgetWithText(AstrPill, 'Air quality is 13 h old');
      expect(note, findsOneWidget);
      expect(tester.widget<AstrPill>(note).quiet, isTrue);
      expect(tester.widget<AstrPill>(note).info, isTrue);
      expect(retry, findsNothing, reason: 'no onRetry, no Retry');
      semantics.dispose();
    });

    testWidgets(
        'loading: one node read US AQI loading, once, with the spinner and no note or Retry',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(bar(
          aqi: AstrCloudAqi(
              state: AstrDataState.loading, note: 'ignored', onRetry: () {})));
      expect(find.bySemanticsLabel('US AQI loading'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsNothing,
          reason: 'the spinner is folded into the one phrase');
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('ignored'), findsNothing);
      expect(retry, findsNothing);
      semantics.dispose();
    });

    testWidgets(
        'unavailable with a note and Retry: a quiet US AQI --, read as US AQI unavailable',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int retries = 0;
      await tester.pumpWidget(bar(
          aqi: AstrCloudAqi(
              state: AstrDataState.unavailable,
              note: 'Air quality unavailable',
              onRetry: () => retries++)));
      final Finder badge = find.widgetWithText(AstrPill, 'US AQI --');
      expect(badge, findsOneWidget);
      expect(tester.widget<AstrPill>(badge).quiet, isTrue);
      expect(find.bySemanticsLabel('US AQI unavailable'), findsOneWidget);
      expect(find.text('Unavailable'), findsNothing,
          reason: 'the cell shows --, never the word');
      expect(find.text('Air quality unavailable'), findsOneWidget);
      expect(retry, findsOneWidget);
      await tester.tap(retry);
      expect(retries, 1);
      semantics.dispose();
    });

    testWidgets('unsupported: the note and no Retry when onRetry is null',
        (WidgetTester tester) async {
      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(
              state: AstrDataState.unavailable,
              note: 'Air quality is not covered here')));
      expect(find.text('Air quality is not covered here'), findsOneWidget);
      expect(find.widgetWithText(AstrPill, 'US AQI --'), findsOneWidget);
      expect(retry, findsNothing);
    });

    testWidgets('Retry needs the note: onRetry alone draws no Retry',
        (WidgetTester tester) async {
      await tester.pumpWidget(bar(
          aqi: AstrCloudAqi(state: AstrDataState.unavailable, onRetry: () {})));
      expect(retry, findsNothing);
    });

    testWidgets(
        'retryBusy draws exactly the loading foot, with no note and no Retry',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
          bar(aqi: const AstrCloudAqi(state: AstrDataState.loading)));
      final Size loadingBar = tester.getSize(find.byType(AstrCloudBar));
      final Size loadingBadge = tester.getSize(find.byType(AstrSpinner));

      await tester.pumpWidget(bar(
          aqi: AstrCloudAqi(
              state: AstrDataState.unavailable,
              note: 'Air quality unavailable',
              onRetry: () {},
              retryBusy: true)));
      expect(find.bySemanticsLabel('US AQI loading'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('Air quality unavailable'), findsNothing);
      expect(retry, findsNothing);
      expect(find.widgetWithText(AstrPill, 'US AQI --'), findsNothing);
      expect(tester.getSize(find.byType(AstrCloudBar)), loadingBar);
      expect(tester.getSize(find.byType(AstrSpinner)), loadingBadge);

      // A busy data foot is the same loading form too.
      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(
              state: AstrDataState.data, value: 42, retryBusy: true)));
      expect(find.bySemanticsLabel('US AQI loading'), findsOneWidget);
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsNothing);
      semantics.dispose();
    });

    testWidgets(
        'the loading, data and unavailable badges are as tall, so nothing jumps',
        (WidgetTester tester) async {
      final Map<String, AstrCloudAqi> feet = <String, AstrCloudAqi>{
        'data': const AstrCloudAqi(state: AstrDataState.data, value: 42),
        'loading': const AstrCloudAqi(state: AstrDataState.loading),
        'unavailable': const AstrCloudAqi(state: AstrDataState.unavailable),
      };
      for (final double scale in <double>[1, 2]) {
        final Map<String, double> heights = <String, double>{};
        for (final MapEntry<String, AstrCloudAqi> foot in feet.entries) {
          await tester.pumpWidget(bar(aqi: foot.value, scale: scale));
          heights[foot.key] = tester.getSize(find.byType(AstrCloudBar)).height;
        }
        expect(heights['loading'], heights['data'],
            reason: 'scale $scale: $heights');
        expect(heights['unavailable'], heights['data'],
            reason: 'scale $scale: $heights');
      }
    });

    testWidgets(
        'a null aqi draws the bar as it was: no badge, and an aqi only adds the foot under the track',
        (WidgetTester tester) async {
      await tester.pumpWidget(bar());
      expect(anyAqiBadge, findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      final Size before = tester.getSize(find.byType(AstrCloudBar));
      final Rect percent = tester.getRect(find.text('35%'));
      final Rect fill = tester.getRect(find.byType(FractionallySizedBox));
      final Rect cloudLabel = tester.getRect(find.text('Cloud Cover'));

      await tester.pumpWidget(
          bar(aqi: const AstrCloudAqi(state: AstrDataState.data, value: 42)));
      final Size after = tester.getSize(find.byType(AstrCloudBar));
      expect(after.width, before.width);
      expect(after.height, greaterThan(before.height));
      expect(tester.getRect(find.text('35%')).size, percent.size);
      expect(tester.getRect(find.text('Cloud Cover')).size, cloudLabel.size);
      expect(tester.getRect(find.byType(FractionallySizedBox)).size, fill.size);
      // The foot sits under the track, leading-aligned.
      expect(
          tester.getTopLeft(find.widgetWithText(AstrPill, 'US AQI 42')).dy,
          greaterThan(
              tester.getRect(find.byType(FractionallySizedBox)).bottom));
      expect(tester.getTopLeft(find.widgetWithText(AstrPill, 'US AQI 42')).dx,
          tester.getTopLeft(find.text('Cloud Cover')).dx);
    });

    testWidgets(
        'the percentage and the track keep their offsets from the top of the bar with or without aqi',
        (WidgetTester tester) async {
      Future<List<double>> offsets(AstrCloudAqi? aqi) async {
        await tester.pumpWidget(bar(aqi: aqi));
        final double top = tester.getTopLeft(find.byType(AstrCloudBar)).dy;
        final double left = tester.getTopLeft(find.byType(AstrCloudBar)).dx;
        return <double>[
          tester.getTopLeft(find.text('35%')).dy - top,
          tester.getTopLeft(find.text('35%')).dx - left,
          tester.getTopLeft(find.byType(FractionallySizedBox)).dy - top,
          tester.getSize(find.byType(FractionallySizedBox)).width,
          tester.getSize(find.byType(FractionallySizedBox)).height,
        ];
      }

      final List<double> plain = await offsets(null);
      expect(
          await offsets(
              const AstrCloudAqi(state: AstrDataState.data, value: 42)),
          plain);
      expect(await offsets(const AstrCloudAqi(state: AstrDataState.loading)),
          plain);
      expect(
          await offsets(const AstrCloudAqi(
              state: AstrDataState.unavailable,
              note: 'Air quality unavailable')),
          plain);
    });

    testWidgets('a data or stale aqi without a value fails the assert',
        (WidgetTester tester) async {
      expect(
          () => AstrCloudAqi(state: AstrDataState.data), throwsAssertionError);
      expect(
          () => AstrCloudAqi(state: AstrDataState.stale), throwsAssertionError);
      expect(() => const AstrCloudAqi(state: AstrDataState.loading),
          returnsNormally);
    });

    group('the foot reads the same in every cloud state', () {
      const AstrCloudAqi foot =
          AstrCloudAqi(state: AstrDataState.data, value: 42);
      final Map<String, Widget Function()> cloudStates =
          <String, Widget Function()>{
        'data': () => bar(aqi: foot),
        'loading': () => bar(aqi: foot, state: AstrCloudBarState.loading),
        'error': () => bar(
            aqi: foot,
            state: AstrCloudBarState.error,
            message: 'Weather unavailable',
            onRetry: () {}),
        'error without Retry': () =>
            bar(aqi: foot, state: AstrCloudBarState.error),
        'compact error with Retry': () => bar(
            aqi: foot,
            state: AstrCloudBarState.error,
            compact: true,
            onRetry: () {}),
        'compact error': () =>
            bar(aqi: foot, state: AstrCloudBarState.error, compact: true),
      };

      testWidgets(
          'same badge, same size, same leading edge, and no AQI Retry from the cloud Retry',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        Size? badgeSize;
        double? badgeLeft;
        double? barLeft;
        for (final MapEntry<String, Widget Function()> entry
            in cloudStates.entries) {
          await tester.pumpWidget(entry.value());
          final Finder badge = find.widgetWithText(AstrPill, 'US AQI 42');
          expect(badge, findsOneWidget, reason: entry.key);
          expect(tester.widget<AstrPill>(badge).tone, AstrTone.auroraGreen,
              reason: entry.key);
          expect(find.bySemanticsLabel('US AQI 42, Good'), findsOneWidget,
              reason: entry.key);
          expect(retry, findsNothing,
              reason: '${entry.key}: the foot has no note, so no AQI Retry');
          badgeSize ??= tester.getSize(badge);
          expect(tester.getSize(badge), badgeSize, reason: entry.key);
          final double left = tester.getTopLeft(badge).dx -
              tester.getTopLeft(find.byType(AstrCloudBar)).dx;
          badgeLeft ??= left;
          expect(left, badgeLeft, reason: entry.key);
          barLeft ??= tester.getTopLeft(find.byType(AstrCloudBar)).dx;
          expect(tester.takeException(), isNull, reason: entry.key);
        }
        semantics.dispose();
      });

      testWidgets(
          'the AQI note and Retry are independent of the cloud error and its Retry',
          (WidgetTester tester) async {
        int aqiRetries = 0;
        int cloudRetries = 0;
        final AstrCloudAqi failed = AstrCloudAqi(
            state: AstrDataState.unavailable,
            note: 'Air quality unavailable',
            onRetry: () => aqiRetries++);
        for (final bool compact in <bool>[false, true]) {
          await tester.pumpWidget(bar(
              aqi: failed,
              state: AstrCloudBarState.error,
              message: 'Weather unavailable',
              compact: compact,
              onRetry: () => cloudRetries++));
          expect(find.text('Air quality unavailable'), findsOneWidget,
              reason: 'compact $compact');
          expect(retry, findsOneWidget,
              reason:
                  'compact $compact: only the AQI Retry is an AstrBusyAction');
          await tester.tap(retry);
          expect(aqiRetries, compact ? 2 : 1);
          expect(cloudRetries, 0,
              reason: 'pressing the AQI Retry never presses the cloud Retry');
        }
      });

      testWidgets(
          'the cloud error group, label and track keep their place with an aqi in the error and compact error',
          (WidgetTester tester) async {
        Future<List<double>> head(AstrCloudAqi? aqi,
            {required bool compact}) async {
          await tester.pumpWidget(bar(
              aqi: aqi,
              state: AstrCloudBarState.error,
              message: 'Weather unavailable',
              compact: compact,
              onRetry: () {}));
          final double top = tester.getTopLeft(find.byType(AstrCloudBar)).dy;
          final Finder msg =
              find.text(compact ? 'Unavailable' : 'Weather unavailable');
          return <double>[
            tester.getTopLeft(find.text('Cloud Cover')).dy - top,
            tester.getTopLeft(msg).dy - top,
            tester.getTopRight(msg).dx,
          ];
        }

        for (final bool compact in <bool>[false, true]) {
          final List<double> plain = await head(null, compact: compact);
          expect(
              await head(
                  const AstrCloudAqi(state: AstrDataState.data, value: 42),
                  compact: compact),
              plain,
              reason: 'compact $compact');
        }
      });
    });

    testWidgets(
        'at AstrLayout.w233 and 200 percent text the foot lays out without overflow, the badge on one line',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(state: AstrDataState.data, value: 162),
          width: w233,
          scale: 2));
      expect(tester.takeException(), isNull);
      final Finder badge = find.widgetWithText(AstrPill, 'US AQI 162');
      final double badgeWidth = tester.getSize(badge).width;
      // The bar pads f21 each side.
      final double free =
          tester.getSize(find.byType(AstrCloudBar)).width - 2 * AstrSpace.f21;
      // ignore: avoid_print
      print(
          'measured at w233 and 200 percent: badge width ${badgeWidth.toStringAsFixed(1)}, free width ${free.toStringAsFixed(1)}');
      expect(badgeWidth, lessThanOrEqualTo(free));
      // One line: as tall as a shorter badge, and never wrapped.
      final Text text = tester.widget<Text>(find.text('US AQI 162'));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      final double oneLine = tester.getSize(find.text('US AQI 162')).height;
      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(state: AstrDataState.data, value: 1),
          width: w233,
          scale: 2));
      expect(oneLine, tester.getSize(find.text('US AQI 1')).height);
      expect(find.bySemanticsLabel('US AQI 1, Good'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
        'at AstrLayout.w233 and 200 percent text a long note wraps and grows, with Retry beside it, no overflow',
        (WidgetTester tester) async {
      const String longNote =
          'Air quality unavailable for this place right now';
      await tester.pumpWidget(bar(
          aqi: AstrCloudAqi(
              state: AstrDataState.unavailable, note: longNote, onRetry: () {}),
          width: w233,
          scale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text(longNote), findsOneWidget);
      expect(retry, findsOneWidget);
      final Finder note = find.widgetWithText(AstrPill, longNote);
      final double wrapped = tester.getSize(note).height;

      await tester.pumpWidget(bar(
          aqi: const AstrCloudAqi(
              state: AstrDataState.unavailable, note: 'Short'),
          width: w233,
          scale: 2));
      expect(
          wrapped,
          greaterThan(
              tester.getSize(find.widgetWithText(AstrPill, 'Short')).height),
          reason: 'the long note wraps onto more lines and the pill grows');
      expect(tester.takeException(), isNull);

      // The same states hold at the widest and at normal text.
      for (final double width in <double>[AstrLayout.w377, w233]) {
        for (final double scale in <double>[1, 2]) {
          await tester.pumpWidget(bar(
              aqi: AstrCloudAqi(
                  state: AstrDataState.stale,
                  value: 301,
                  note: longNote,
                  onRetry: () {}),
              width: width,
              scale: scale));
          expect(tester.takeException(), isNull,
              reason: 'width $width scale $scale');
        }
      }
    });

    testWidgets('AstrConditionsCard passes the foot through to its cloud bar',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const SizedBox(
            width: AstrLayout.w377,
            child: AstrConditionsCard(
              title: 'Tonight',
              subtitle: 'Paris',
              cloud: 35,
              aqi: AstrCloudAqi(state: AstrDataState.data, value: 42),
            ),
          ),
          still: true));
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsOneWidget);
      await tester.pumpWidget(_host(
          const SizedBox(
            width: AstrLayout.w377,
            child: AstrConditionsCard(
                title: 'Tonight', subtitle: 'Paris', cloud: 35),
          ),
          still: true));
      expect(anyAqiBadge, findsNothing);
    });
  });

  // UI-SPEC contract 5: the hero draws notes in the data state.
  group('AstrSkyHero data-state notes', () {
    Widget hero(AstrSkyHero child, {double scale = 1}) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: Scaffold(
                body: SingleChildScrollView(child: Center(child: child)))));

    testWidgets(
        'each note is a plain line after Best time and the note, with no icon, pill or Retry',
        (WidgetTester tester) async {
      await tester.pumpWidget(hero(AstrSkyHero(
        title: 'Starry skies',
        cause: 'Limited by haze',
        bestTime: 'Best time: 21:00 - 02:00',
        note: 'Showing the previous place',
        notes: const <String>[
          'Haze unavailable, assuming clear air',
          'Moon data is partial'
        ],
        onRetry: () {},
      )));
      final List<double> tops = <double>[
        for (final String t in <String>[
          'Limited by haze',
          'Best time: 21:00 - 02:00',
          'Showing the previous place',
          'Haze unavailable, assuming clear air',
          'Moon data is partial',
        ])
          tester.getTopLeft(find.text(t)).dy,
      ];
      for (int i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]),
            reason: 'line $i follows line ${i - 1}');
      }
      expect(
          tester
              .widget<Text>(find.text('Haze unavailable, assuming clear air'))
              .style,
          AstrText.labelSm);
      expect(find.byType(AstrPill), findsNothing);
      expect(find.byType(AstrBusyAction), findsNothing,
          reason: 'Retry is for the unavailable state only');
      expect(find.byType(Icon), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('notes draw without a Best time, and none draws nothing extra',
        (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(
          title: 'Starry skies',
          cause: 'Limited by haze',
          notes: <String>['Haze unavailable, assuming clear air'])));
      expect(find.text('Haze unavailable, assuming clear air'), findsOneWidget);
      await tester.pumpWidget(hero(
          const AstrSkyHero(title: 'Starry skies', cause: 'Limited by haze')));
      expect(find.text('Haze unavailable, assuming clear air'), findsNothing);
    });

    testWidgets('the loading hero ignores notes, as before',
        (WidgetTester tester) async {
      await tester.pumpWidget(hero(const AstrSkyHero(
          state: AstrHeroState.loading, notes: <String>['A note'])));
      expect(find.text('A note'), findsNothing);
    });

    testWidgets('long notes reflow at 200 percent text without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(hero(
          const AstrSkyHero(
              title: 'Starry skies',
              cause: 'Limited by haze',
              notes: <String>[
                'Air quality is unavailable, so the sky is read assuming clear air.',
              ]),
          scale: 2));
      expect(tester.takeException(), isNull);
      expect(
          find.text(
              'Air quality is unavailable, so the sky is read assuming clear air.'),
          findsOneWidget);
    });
  });

  // The last group of this file, on purpose: the app's real Satoshi and Inter
  // files are loaded by its tests and stay loaded for the rest of the file.
  // The default test font draws MOONRISE about half as wide again as Satoshi
  // Medium, so a form asserted with it would not be the phone's (plan 19-40).
  group('with the real faces (plan 19-40)', () {
    // How the rise and set cells and the card pair adapt, measured with the
    // faces the phone draws.
    Widget fourTimes({
      required double width,
      double scale = 1,
      AstrDataState state = AstrDataState.data,
      String? note,
      VoidCallback? onRetry,
      bool busy = false,
    }) =>
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: AstrEventTimes(
                state: state,
                sunrise: const AstrTimeValue.time('06:12'),
                sunset: const AstrTimeValue.time('18:47'),
                moonrise: const AstrTimeValue.time('21:30'),
                moonset: const AstrTimeValue.time('08:02'),
                note: note,
                onRetry: onRetry,
                retryBusy: busy,
              ),
            ),
          ),
          textScale: scale,
        );

    List<Rect> cellRects(WidgetTester tester) => tester
        .widgetList<AstrTimeCell>(find.byType(AstrTimeCell))
        .map((AstrTimeCell c) => tester.getRect(find.byWidget(c)))
        .toList();

    // Whether every label sits on one line: its paragraph is as high as one
    // line of the label style.
    void expectLabelsWhole(WidgetTester tester, List<String> labels, double scale) {
      final TextPainter one = TextPainter(
          text: TextSpan(text: 'A', style: AstrText.labelSm),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale))
        ..layout();
      final double line = one.height;
      one.dispose();
      for (final String label in labels) {
        expect(tester.getSize(find.text(label)).height, closeTo(line, 0.5), reason: '$label is on one line');
      }
    }

    testWidgets('MOONRISE in AstrText.labelSm is narrower than 60 with the real faces',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      final TextPainter painter = TextPainter(
          text: TextSpan(text: 'MOONRISE', style: AstrText.labelSm), textDirection: TextDirection.ltr)
        ..layout();
      final double width = painter.width;
      painter.dispose();
      // About 80 in the default test font, 52.64 in Satoshi Medium.
      expect(width, lessThan(60));
      expect(width, closeTo(52.64, 0.2));
    });

    testWidgets('a row of four that fits stays one row, with the rectangles it had', (WidgetTester tester) async {
      await loadRealFonts(tester);
      await tester.pumpWidget(fourTimes(width: 390));
      // Measured before the change.
      expect(cellRects(tester), const <Rect>[
        Rect.fromLTRB(0, 0, 91.5, 55),
        Rect.fromLTRB(99.5, 0, 191, 55),
        Rect.fromLTRB(199, 0, 290.5, 55),
        Rect.fromLTRB(298.5, 0, 390, 55),
      ].map((Rect r) => r.shift(tester.getTopLeft(find.byType(AstrEventTimes)))).toList());
      expectLabelsWhole(tester, const <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET'], 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a quarter cell that cannot hold MOONRISE stands the cells two by two, f8 apart',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      // About the row of the conditions card on a phone 320 wide.
      await tester.pumpWidget(fourTimes(width: 250));
      final Offset origin = tester.getTopLeft(find.byType(AstrEventTimes));
      expect(
          cellRects(tester),
          const <Rect>[
            Rect.fromLTRB(0, 0, 121, 55),
            Rect.fromLTRB(129, 0, 250, 55),
            Rect.fromLTRB(0, 63, 121, 118),
            Rect.fromLTRB(129, 63, 250, 118),
          ].map((Rect r) => r.shift(origin)).toList(),
          reason: 'sun above moon, f8 between cells and between rows');
      expectLabelsWhole(tester, const <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET'], 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the cell and its hairline count: two rows just below the switch, one row at it',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      // The label is 52.64 wide: a quarter cell needs it plus 2 * (3 + 1), and
      // four of them and three gaps of 8 need 266.56.
      await tester.pumpWidget(fourTimes(width: 266.5));
      expect(cellRects(tester).map((Rect r) => r.top).toSet().length, 2, reason: 'two rows');
      await tester.pumpWidget(fourTimes(width: 267));
      expect(cellRects(tester).map((Rect r) => r.top).toSet().length, 1, reason: 'one row');
      expectLabelsWhole(tester, const <String>['MOONRISE'], 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('enlarged text takes two rows and does not overflow', (WidgetTester tester) async {
      await loadRealFonts(tester);
      await tester.pumpWidget(fourTimes(width: 330, scale: 2));
      final List<Rect> rects = cellRects(tester);
      expect(rects.map((Rect r) => r.top).toSet().length, 2);
      expect(rects[0].top, rects[1].top);
      expect(rects[2].top, rects[3].top);
      expect(rects[0].bottom + AstrSpace.f8, rects[2].top);
      expectLabelsWhole(tester, const <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET'], 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('loading, --:-- and Retry take the same form as the times at the same width',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      // The form is the columns and the number of rows: a spinner is taller
      // than a time, so heights differ, but never the structure.
      List<List<double>> form() => <List<double>>[
            cellRects(tester).map((Rect r) => r.left).toList(),
            cellRects(tester).map((Rect r) => r.right).toList(),
            <double>[cellRects(tester).map((Rect r) => r.top).toSet().length.toDouble()],
          ];
      await tester.pumpWidget(fourTimes(width: 250));
      final List<List<double>> data = form();
      expect(data[2], <double>[2]);
      await tester.pumpWidget(fourTimes(width: 250, state: AstrDataState.loading));
      expect(form(), data, reason: 'loading');
      await tester.pumpWidget(fourTimes(width: 250, note: 'Rise and set times unavailable today', onRetry: () {}));
      expect(form(), data, reason: 'a note and its Retry');
      expect(find.byType(AstrBusyAction), findsOneWidget);
      await tester.pumpWidget(fourTimes(width: 250, note: 'Rise and set times unavailable today', onRetry: () {}, busy: true));
      expect(form(), data, reason: 'a running Retry is the loading form');
      expect(find.byType(AstrSpinner), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a row of two cells stays one row at every width and text size', (WidgetTester tester) async {
      await loadRealFonts(tester);
      for (final (double width, double scale) in <(double, double)>[(250, 1), (330, 2), (167, 2)]) {
        await tester.pumpWidget(_host(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const AstrEventTimes(events: <AstrEventTime>[
                AstrEventTime('RISES', AstrTimeValue.time('21:04')),
                AstrEventTime('SETS', AstrTimeValue.time('04:10')),
              ]),
            ),
          ),
          textScale: scale,
        ));
        expect(tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).length, 2);
        expect(cellRects(tester).map((Rect r) => r.top).toSet().length, 1, reason: '$width wide at $scale');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a screen reader reads the four cells in the same order', (WidgetTester tester) async {
      await loadRealFonts(tester);
      final SemanticsHandle semantics = tester.ensureSemantics();
      List<String> order() {
        final List<String> labels = <String>[];
        void walk(SemanticsNode node) {
          if (node.label.isNotEmpty) labels.add(node.label);
          node.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder).forEach(walk);
        }

        // ignore: deprecated_member_use
        walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
        return labels
            .where((String l) => <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET'].any(l.contains))
            .map((String l) => l.split(RegExp(r'\s+')).first)
            .toList();
      }

      await tester.pumpWidget(fourTimes(width: 390));
      final List<String> one = order();
      await tester.pumpWidget(fourTimes(width: 250));
      expect(order(), one);
      expect(one, <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']);
      semantics.dispose();
    });

    // The VISIBILITY and MOON cards in a pair (GAP2-3.4, plan 19-40): side by
    // side while each half holds a card at the person's text size, otherwise
    // one above the other, each the full width of the pair.
    Widget pairHost({required double width, double scale = 1, required Widget first, required Widget second}) => _host(
          SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: AstrCardPair(first: first, second: second)),
            ),
          ),
          textScale: scale,
        );

    const List<AstrVisibilityCard> visibilityStates = <AstrVisibilityCard>[
      AstrVisibilityCard(zone: 7, mpsas: 18.35),
      AstrVisibilityCard(zone: 3, mpsas: 20.8, state: AstrDataState.stale, note: 'Updated 3 days ago'),
      AstrVisibilityCard(zone: 3, mpsas: 0, state: AstrDataState.loading),
      AstrVisibilityCard(zone: 3, mpsas: 0, state: AstrDataState.unavailable, note: 'Offline'),
    ];
    final List<AstrMoonCard> moonStates = <AstrMoonCard>[
      const AstrMoonCard(angle: 100, illumination: 0.7),
      const AstrMoonCard(angle: 0, state: AstrDataState.loading),
      const AstrMoonCard(angle: 0, state: AstrDataState.unavailable),
      AstrMoonCard(angle: 0, state: AstrDataState.unavailable, onRetry: () {}),
      const AstrMoonCard(angle: 0, state: AstrDataState.unavailable, note: 'Not supported', spoken: 'Moon phase not supported for this date'),
    ];

    Rect rectOf(WidgetTester tester, Type type, int i) => tester.getRect(find.byType(type).at(i));

    testWidgets('on a phone 360 or 390 wide at normal text the pair is side by side, equal halves, 165 high',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      // The pair's width on Home: the screen less its 21 gutters, up to 377.
      for (final double width in <double>[318, 348, 377]) {
        await tester.pumpWidget(pairHost(
            width: width, first: const AstrVisibilityCard(zone: 7, mpsas: 18.35), second: const AstrMoonCard(angle: 100)));
        final Offset o = tester.getTopLeft(find.byType(AstrCardPair));
        final double half = (width - AstrSpace.f13) / 2;
        expect(rectOf(tester, AstrVisibilityCard, 0), Rect.fromLTWH(o.dx, o.dy, half, 165), reason: '$width wide: first');
        expect(rectOf(tester, AstrMoonCard, 0), Rect.fromLTWH(o.dx + half + AstrSpace.f13, o.dy, half, 165),
            reason: '$width wide: second');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a card alone at normal text is 144 by 165', (WidgetTester tester) async {
      await loadRealFonts(tester);
      await tester.pumpWidget(_host(const AstrVisibilityCard(zone: 7, mpsas: 18.35)));
      expect(tester.getSize(find.byType(AstrVisibilityCard)), const Size(144, 165));
      await tester.pumpWidget(_host(const AstrMoonCard(angle: 100)));
      expect(tester.getSize(find.byType(AstrMoonCard)), const Size(144, 165));
    });

    testWidgets('VISIBILITY and the widest pill fit the head of a card 144 wide', (WidgetTester tester) async {
      await loadRealFonts(tester);
      for (final AstrVisibilityCard card in <AstrVisibilityCard>[
        const AstrVisibilityCard(zone: 7, mpsas: 18.35),
        const AstrVisibilityCard(zone: 3, mpsas: 0, state: AstrDataState.unavailable),
      ]) {
        await tester.pumpWidget(_host(card));
        expect(tester.renderObject<RenderParagraph>(find.text('VISIBILITY')).didExceedMaxLines, isFalse);
        // The label's slot, beside the pill, holds the whole word (47.02).
        expect(tester.getSize(find.text('VISIBILITY')).width, greaterThanOrEqualTo(47.1), reason: 'the whole word');
      }
    });

    testWidgets('on a phone 320 wide at normal text VISIBILITY stands above MOON, f13 apart, each the width of the pair',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      await tester.pumpWidget(pairHost(
          width: 278, first: const AstrVisibilityCard(zone: 7, mpsas: 18.35), second: const AstrMoonCard(angle: 100)));
      final Offset o = tester.getTopLeft(find.byType(AstrCardPair));
      final Rect first = rectOf(tester, AstrVisibilityCard, 0);
      final Rect second = rectOf(tester, AstrMoonCard, 0);
      expect(first, Rect.fromLTWH(o.dx, o.dy, 278, 165));
      expect(second, Rect.fromLTWH(o.dx, first.bottom + AstrSpace.f13, 278, 165));
      expect(tester.renderObject<RenderParagraph>(find.text('VISIBILITY')).didExceedMaxLines, isFalse,
          reason: 'the label VISIBILITY is not cut');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 390 wide and 150 percent, and at 320 wide and 200 percent, no card overflows in any state',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      for (final (double width, double scale) in <(double, double)>[(348, 1.5), (278, 2)]) {
        for (final AstrVisibilityCard vis in visibilityStates) {
          for (final AstrMoonCard moon in moonStates) {
            await tester.pumpWidget(pairHost(width: width, scale: scale, first: vis, second: moon));
            final Rect first = rectOf(tester, AstrVisibilityCard, 0);
            final Rect second = rectOf(tester, AstrMoonCard, 0);
            final String where = '$width wide at $scale: ${vis.state.name} / ${moon.state.name}';
            expect(tester.takeException(), isNull, reason: where);
            expect(first.width, width, reason: where);
            expect(second.width, width, reason: where);
            expect(first.height, greaterThanOrEqualTo(165), reason: where);
            expect(second.height, greaterThanOrEqualTo(165), reason: where);
            expect(second.top, first.bottom + AstrSpace.f13, reason: where);
            expect(tester.renderObject<RenderParagraph>(find.text('VISIBILITY')).didExceedMaxLines, isFalse, reason: where);
          }
        }
      }
    });

    testWidgets('cards that stand side by side are equally high, the taller content deciding',
        (WidgetTester tester) async {
      await loadRealFonts(tester);
      await tester.pumpWidget(pairHost(
          width: 377,
          first: const AstrVisibilityCard(
              zone: 3,
              mpsas: 20.8,
              state: AstrDataState.stale,
              note: 'Updated three days ago because the connection was lost while you were away from any signal'),
          second: const AstrMoonCard(angle: 100)));
      final Rect first = rectOf(tester, AstrVisibilityCard, 0);
      final Rect second = rectOf(tester, AstrMoonCard, 0);
      expect(first.top, second.top, reason: 'side by side');
      expect(first.height, greaterThan(165), reason: 'the long note grew the card');
      expect(second.height, first.height);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the moon and its stand-ins sit in the same place at every size', (WidgetTester tester) async {
      await loadRealFonts(tester);
      for (final (double width, double scale) in <(double, double)>[(318, 1), (348, 1.5), (278, 2)]) {
        final List<Offset> centres = <Offset>[];
        for (final AstrMoonCard moon in moonStates.take(3)) {
          await tester.pumpWidget(pairHost(width: width, scale: scale, first: const AstrVisibilityCard(zone: 7, mpsas: 18.35), second: moon));
          final Rect card = rectOf(tester, AstrMoonCard, 0);
          centres.add(tester.getCenter(find.byType(Image)) - card.topLeft);
        }
        expect(centres[1], centres[0], reason: '$width wide at $scale: loading');
        expect(centres[2], centres[0], reason: '$width wide at $scale: unavailable');
      }
    });
  });
}
