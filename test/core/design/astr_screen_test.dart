// The screen frame (website/AGENTS.md, Colour roles and Proportion): the page
// ground is space grey 950, the system bars follow AstrTheme.overlay, content
// stays clear of the top bar and the nav bar, pull-to-refresh is drawn in the
// text role on ink, and a pushed screen's header has a 34 back tile with a 55
// hit area, a step-3 title and a muted subtitle. Section headers are small
// labels with an optional trailing widget. The startup composition (website
// components/screen.mdx, Startup) is the app's mark with no container, a ring
// and the Astr wordmark at type step 2 over the Moffat glow in deep space 900
// on a space grey 950 ground, with no loader, played on fake time as the Time
// ladder: the logo fades in over f55, dips over f21 and is released over f89
// on the spring while the ring grows and the wordmark fades in, the status
// follows, the introduction ends at 1752 ms, and the f55 exit starts only when
// it has run and the caller says ready, so it ends 2160 ms after the first frame
// at the earliest. Every duration below is built from AstrTime, never a
// literal. A failure never exits. Reduced motion shows the final brand at
// once. It scrolls rather than clips at 200% text and short heights, and
// nothing timed drives its status or readiness. The hand-off composes the
// dimmed Home and the logo spinner as the startup leaves.
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_gradients.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const EdgeInsets _viewPadding = EdgeInsets.only(top: AstrSpace.f34, bottom: AstrSpace.f21);

Widget _host(Widget child, {EdgeInsets padding = _viewPadding}) => MaterialApp(
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: padding),
          child: child,
        ),
      ),
    );

Text _text(WidgetTester tester, String data) => tester.widget<Text>(find.text(data));

/// The transparent Astr mark the app ships (`/astr-mark.png` on the web).
const AssetImage _logo = AssetImage('assets/icons/astr/astr-mark.png');

Widget _startup(Widget child, {bool still = false, double textScale = 1}) => MaterialApp(
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              padding: _viewPadding, disableAnimations: still, textScaler: TextScaler.linear(textScale)),
          child: child,
        ),
      ),
    );

final Finder _logoImage = find.byWidgetPredicate((Widget w) => w is Image && w.image == _logo);

/// The fade of the logo alone.
FadeTransition _logoFade(WidgetTester tester) => tester.widget<FadeTransition>(find.ancestor(of: _logoImage, matching: find.byType(FadeTransition)).first);

/// The scale of the logo: 1 at rest, the mark size over the logo size at the dip.
ScaleTransition _logoScale(WidgetTester tester) => tester.widget<ScaleTransition>(find.ancestor(of: _logoImage, matching: find.byType(ScaleTransition)).first);

/// The fade of the wordmark alone.
FadeTransition _wordmarkFade(WidgetTester tester) => tester.widget<FadeTransition>(find.ancestor(of: find.text('Astr'), matching: find.byType(FadeTransition)).first);

/// The fade of the whole screen, the outermost one inside the startup.
FadeTransition _exitFade(WidgetTester tester) =>
    tester.widget<FadeTransition>(find.descendant(of: find.byType(AstrStartup), matching: find.byType(FadeTransition)).first);

/// The fade that brings the status line in, the nearest one above its text.
FadeTransition _statusFade(WidgetTester tester, String status) =>
    tester.widget<FadeTransition>(find.ancestor(of: find.text(status), matching: find.byType(FadeTransition)).first);

/// The implicit fade that gives the status way once the app is ready.
AnimatedOpacity _statusGivesWay(WidgetTester tester, String status) =>
    tester.widget<AnimatedOpacity>(find.ancestor(of: find.text(status), matching: find.byType(AnimatedOpacity)).first);

final Finder _ring = find.byWidgetPredicate((Widget w) => w is CustomPaint && w.painter is AstrStartupRingPainter);

AstrStartupRingPainter _ringPainter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_ring).painter! as AstrStartupRingPainter;

// The Time ladder, as sums of AstrTime: the release follows the fade and the
// dip, the introduction ends when the brand has held for one more f55, and the
// exit takes f55 more. The controllers complete on the first frame after their
// duration, so a boundary is probed one millisecond either side.
final Duration _release = AstrTime.f55 + AstrTime.f21;
final Duration _ringEnd = _release + AstrTime.f89;
final Duration _intro = _ringEnd + AstrTime.f55;
final Duration _earliestEnd = _intro + AstrTime.f55;
const Duration _edge = Duration(milliseconds: 1);
const Duration _step = Duration(milliseconds: 4);

/// Fake time counted from the first frame: [to] pumps up to an absolute moment.
class _Clock {
  Duration now = Duration.zero;

  Future<void> to(WidgetTester tester, Duration moment) async {
    await tester.pump(moment - now);
    now = moment;
  }
}

void main() {
  group('AstrScreen', () {
    testWidgets('paints the space grey 950 ground with the background behind everything', (WidgetTester tester) async {
      const Key sky = Key('sky');
      const Key content = Key('content');
      await tester.pumpWidget(_host(const AstrScreen(
        background: SizedBox.expand(key: sky),
        body: SizedBox.expand(key: content),
      )));

      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AstrColors.spaceGrey[950]);

      final Stack stack = tester.widget<Stack>(find.descendant(of: find.byType(Scaffold), matching: find.byType(Stack)).first);
      expect(stack.children.first, isA<Positioned>());
      expect(find.descendant(of: find.byWidget(stack.children.first), matching: find.byKey(sky)), findsOneWidget);
      expect(find.descendant(of: find.byWidget(stack.children.last), matching: find.byKey(content)), findsOneWidget);
      expect(tester.getRect(find.byKey(sky)), tester.getRect(find.byType(Scaffold)));
    });

    testWidgets('applies AstrTheme.overlay to the system bars', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrScreen(body: SizedBox.expand())));
      final AnnotatedRegion<SystemUiOverlayStyle> region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byWidgetPredicate((Widget w) => w is AnnotatedRegion<SystemUiOverlayStyle> && w.value == AstrTheme.overlay));
      expect(region.value, AstrTheme.overlay);
    });

    testWidgets('keeps the header below the top padding and the body under it', (WidgetTester tester) async {
      const Key header = Key('header');
      const Key body = Key('body');
      await tester.pumpWidget(_host(const AstrScreen(
        header: SizedBox(key: header, height: AstrSpace.f55),
        body: SizedBox.expand(key: body),
      )));

      expect(tester.getTopLeft(find.byKey(header)).dy, AstrSpace.f34);
      expect(tester.getTopLeft(find.byKey(body)).dy, AstrSpace.f34 + AstrSpace.f55);
      // The bottom is not inset: the body runs under the nav bar.
      expect(tester.getBottomLeft(find.byKey(body)).dy, tester.getBottomLeft(find.byType(Scaffold)).dy);
    });

    testWidgets('scrollPadding clears the nav bar, or only the bottom inset', (WidgetTester tester) async {
      late EdgeInsets under;
      late EdgeInsets clear;
      await tester.pumpWidget(_host(Builder(builder: (BuildContext context) {
        under = AstrScreen.scrollPadding(context);
        clear = AstrScreen.scrollPadding(context, underNavBar: false);
        return const SizedBox.shrink();
      })));

      expect(
          under,
          const EdgeInsets.fromLTRB(
              AstrSpace.f21, AstrSpace.f21, AstrSpace.f21, AstrNavBar.height + AstrSpace.f55 + AstrSpace.f21));
      expect(clear, const EdgeInsets.fromLTRB(AstrSpace.f21, AstrSpace.f21, AstrSpace.f21, AstrSpace.f34 + AstrSpace.f21));
    });

    testWidgets('a pull calls onRefresh, and the indicator is text on ink with an f2 stroke', (WidgetTester tester) async {
      int refreshes = 0;
      await tester.pumpWidget(_host(AstrScreen(
        onRefresh: () async => refreshes++,
        body: ListView(children: const <Widget>[SizedBox(height: AstrSpace.f144), Text('Row')]),
      )));

      final RefreshIndicator indicator = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
      expect(indicator.color, AstrRoles.text);
      expect(indicator.backgroundColor, AstrRoles.ink);
      expect(indicator.strokeWidth, AstrSpace.f2);

      await tester.fling(find.text('Row'), const Offset(0, AstrSpace.f144 + AstrSpace.f144), AstrSpace.f144 * AstrSpace.f8);
      await tester.pumpAndSettle();
      expect(refreshes, 1);
    });

    testWidgets('has no refresh indicator without onRefresh', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrScreen(body: SizedBox.expand())));
      expect(find.byType(RefreshIndicator), findsNothing);
    });
  });

  testWidgets('a scrolling header goes with the list and the pinned strip stays at the top', (WidgetTester tester) async {
    await tester.pumpWidget(_host(AstrScreen(
      header: const AstrScreenHeader(title: 'Celestial Objects'),
      scrollHeader: true,
      pinned: const SizedBox(height: AstrSpace.f34, child: Text('Planets')),
      body: ListView(children: <Widget>[for (int i = 0; i < 40; i++) SizedBox(height: AstrSpace.f55, child: Text('Row $i'))]),
    )));
    final double stuck = tester.getTopLeft(find.text('Planets')).dy;
    expect(tester.getTopLeft(find.text('Celestial Objects')).dy, lessThan(stuck));
    await tester.drag(find.text('Row 3'), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Celestial Objects').hitTestable(), findsNothing);
    // Once the header has gone, the strip sits 13 under the safe top.
    expect(tester.getTopLeft(find.text('Planets')).dy, _viewPadding.top + AstrSpace.f13);
  });

  group('AstrScreenHeader', () {
    testWidgets('shows a step-3 title and a small back tile with a 55 hit area', (WidgetTester tester) async {
      int backs = 0;
      await tester.pumpWidget(_host(Scaffold(
        body: AstrScreenHeader(title: 'Locations', onBack: () => backs++, backIcon: Icons.arrow_back),
      )));

      expect(_text(tester, 'Locations').style, AstrText.display(3));
      expect(_text(tester, 'Locations').maxLines, 2);

      final AstrGlassTile tile = tester.widget<AstrGlassTile>(find.byType(AstrGlassTile));
      expect(tile.size, AstrTileSize.sm);
      expect(tile.label, 'Back');
      expect(tile.icon, Icons.arrow_back);

      final Size hit = tester.getSize(find.byType(AstrHitTarget));
      expect(hit.width, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(hit.height, greaterThanOrEqualTo(AstrSize.touchTarget));

      await tester.tap(find.byType(AstrGlassTile));
      expect(backs, 1);
      // A tap in the hit area's margin also goes back.
      await tester.tapAt(tester.getTopLeft(find.byType(AstrHitTarget)) + const Offset(AstrSpace.f3, AstrSpace.f3));
      expect(backs, 2);
    });

    testWidgets('the subtitle is muted body text and actions sit at the end', (WidgetTester tester) async {
      const Key action = Key('action');
      await tester.pumpWidget(_host(const Scaffold(
        body: AstrScreenHeader(
          title: 'Forecast',
          subtitle: 'Seven nights',
          actions: <Widget>[AstrHitTarget(child: SizedBox.square(key: action, dimension: AstrSpace.f34))],
        ),
      )));

      expect(_text(tester, 'Seven nights').style, AstrText.body.copyWith(color: AstrRoles.muted));
      expect(find.byType(AstrGlassTile), findsNothing);
      final double screenRight = tester.getSize(find.byType(Scaffold)).width;
      // The action's tile, not its hit area, ends on the body's 21 margin.
      expect(tester.getTopRight(find.byKey(action)).dx, screenRight - AstrSpace.f21);
      expect(tester.getTopLeft(find.byKey(action)).dx, greaterThan(tester.getTopRight(find.text('Forecast')).dx));
      // The title and subtitle are centred on the screen.
      expect(tester.getCenter(find.text('Forecast')).dx, closeTo(screenRight / 2, 0.5));
      expect(tester.getCenter(find.text('Seven nights')).dx, closeTo(screenRight / 2, 0.5));
    });

    testWidgets('the back tile sits on the 21 margin and the title stays centred', (WidgetTester tester) async {
      await tester.pumpWidget(_host(Scaffold(
        body: AstrScreenHeader(title: 'Mercury', onBack: () {}, backIcon: Icons.chevron_left),
      )));
      final double screenRight = tester.getSize(find.byType(Scaffold)).width;
      expect(tester.getTopLeft(find.byType(AstrGlassTile)).dx, AstrSpace.f21);
      expect(tester.getCenter(find.text('Mercury')).dx, closeTo(screenRight / 2, 0.5));
    });

    test('a back action needs a back icon', () {
      expect(() => AstrScreenHeader(title: 'Locations', onBack: () {}), throwsAssertionError);
    });
  });

  group('AstrStartup', () {
    const String waiting = 'Loading sky data';

    testWidgets('the mark has no container, the wordmark is step 2 pulled up f21, and there is no loader', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting), still: true));

      expect(_logoImage, findsOneWidget);
      expect(tester.getSize(_logoImage), const Size.square(AstrSize.markLarge));
      final Finder startup = find.byType(AstrStartup);
      for (final Type container in <Type>[ClipRRect, ClipOval, ClipPath]) {
        expect(find.descendant(of: startup, matching: find.byType(container)), findsNothing, reason: 'no clip: $container');
      }
      expect(find.ancestor(of: _logoImage, matching: find.byType(DecoratedBox)), findsNothing, reason: 'no ground, no corner radius');
      expect(tester.widget<Image>(_logoImage).fit, isNull, reason: 'the pixels are drawn as they are');

      expect(_text(tester, 'Astr').style, AstrText.display(2));
      final double wordmarkTop = tester.getTopLeft(find.text('Astr')).dy;
      final double logoBottom = tester.getBottomLeft(_logoImage).dy;
      expect(wordmarkTop - logoBottom, AstrSpace.f3 - AstrSpace.f21, reason: 'an f3 gap pulled up by f21');
      // The pull-up shortens the column: the status line sits f34 under the
      // wordmark, and the whole column is f21 shorter than without the pull.
      final double wordmarkBottom = tester.getBottomLeft(find.text('Astr')).dy;
      expect(tester.getTopLeft(find.text(waiting)).dy - wordmarkBottom, AstrSpace.f34);
      expect(tester.getTopLeft(find.text(waiting)).dy - tester.getTopLeft(_logoImage).dy,
          closeTo(AstrSize.markLarge + AstrSpace.f3 - AstrSpace.f21 + tester.getSize(find.text('Astr')).height + AstrSpace.f34, 0.001));

      expect(find.byType(AstrSpinner), findsNothing, reason: 'the startup shows no loader');
      expect(find.byType(Icon), findsNothing, reason: 'no star');
      // Centred in the safe area.
      final double centre = tester.getSize(find.byType(Scaffold)).width / 2;
      expect(tester.getCenter(_logoImage).dx, centre);
      expect(tester.getCenter(find.text('Astr')).dx, centre);
    });

    testWidgets('the ground is space grey 950 with the Moffat glow in deep space 900 at full strength', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting), still: true));

      final Finder glow = find.byWidgetPredicate((Widget w) =>
          w is DecoratedBox && (w.decoration as BoxDecoration?)?.gradient == AstrGradients.moffat(AstrColors.deepSpace[900]!));
      expect(glow, findsOneWidget);
      final Finder ground = find.ancestor(of: glow, matching: find.byWidgetPredicate((Widget w) => w is ColoredBox && w.color == AstrColors.spaceGrey[950]));
      expect(ground, findsOneWidget, reason: 'the glow sits on the space grey 950 ground');
      expect(find.ancestor(of: glow, matching: find.byType(Opacity)), findsNothing, reason: 'full strength, not magnitude three');
      expect(find.byWidgetPredicate((Widget w) => w is DecoratedBox && (w.decoration as BoxDecoration?)?.gradient is LinearGradient), findsNothing,
          reason: 'no atmospheric extinction sky');
    });

    testWidgets('the status is step -2, muted; none shows no message; a failure replaces it', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting), still: true));
      expect(_text(tester, waiting).style, AstrType.style(-2).copyWith(fontWeight: FontWeight.w400, color: AstrRoles.muted));

      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo), still: true));
      expect(find.byType(Text), findsOneWidget, reason: 'only the wordmark: no invented status or percentage');
      expect(find.byType(AstrSpinner), findsNothing);
    });

    testWidgets('the logo fades in over f55, dips over f21 to the golden minor and is released on the spring', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting)));
      expect(_logoFade(tester).opacity.value, 0);
      expect(_logoScale(tester).scale.value, 1);

      await clock.to(tester, AstrTime.f55 ~/ 2);
      expect(_logoFade(tester).opacity.value, closeTo(AstrCurves.orbitOut.transform(0.5), 0.001), reason: 'orbit out');
      await clock.to(tester, AstrTime.f55); // 408
      expect(_logoFade(tester).opacity.value, 1);
      expect(_logoScale(tester).scale.value, 1);

      const double dip = AstrSize.mark / AstrSize.markLarge;
      await clock.to(tester, _release - AstrTime.f21 ~/ 2);
      expect(_logoScale(tester).scale.value, closeTo(1 + (dip - 1) * AstrCurves.orbitOut.transform(0.5), 0.001));
      await clock.to(tester, _release); // 504: the golden minor of the size
      expect(_logoScale(tester).scale.value, closeTo(dip, 0.001));
      expect(dip, closeTo(0.618, 0.001));
      expect(_logoFade(tester).opacity.value, 1);

      // The release on the spring: the peak of 1.27 on the 0.382 of travel.
      double peak = 0;
      for (Duration at = _release + _step; at < _ringEnd; at += _step) {
        await clock.to(tester, at);
        final double scale = _logoScale(tester).scale.value;
        peak = peak < scale ? scale : peak;
        if (at == _release + AstrTime.f89 ~/ 2) {
          expect(scale, closeTo(dip + (1 - dip) * AstrCurves.spring.transform(0.5), 0.001));
        }
      }
      expect(peak, closeTo(dip + (1 - dip) * 1.2728, 0.01));
      expect(peak, closeTo(1.10, 0.01), reason: 'the overshoot is about ten percent');
      await clock.to(tester, _ringEnd + _edge);
      expect(_logoScale(tester).scale.value, 1);
      // The logo box never changes size, so the layout never moves.
      expect(tester.getSize(_logoImage), const Size.square(AstrSize.markLarge));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the ring is painted from 504 to 1344 ms, growing on orbit out with a Mag fade to transparent', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting)));
      await clock.to(tester, _release - _edge);
      expect(_ring, findsNothing, reason: 'the release has not started');

      await clock.to(tester, _release + _edge);
      expect(_ring, findsOneWidget);
      final AstrStartupRingPainter first = _ringPainter(tester);
      expect(first.strokeWidth, AstrSpace.f2);
      expect(first.diameter, closeTo(AstrSize.markLarge, 1));
      expect(first.color.a, closeTo(Mag.m2, 0.01));

      final List<double> diameters = <double>[];
      final List<double> alphas = <double>[];
      for (Duration at = _release + _step; at < _ringEnd - _step; at += _step) {
        await clock.to(tester, at);
        final AstrStartupRingPainter ring = _ringPainter(tester);
        expect(ring.diameter, inInclusiveRange(AstrSize.markLarge, AstrLayout.w233));
        expect(ring.color.withValues(alpha: 1), AstrRoles.accent, reason: 'the accent, never recoloured by hue');
        if ((at - _release).inMicroseconds % AstrTime.f21.inMicroseconds == 0) {
          diameters.add(ring.diameter);
          alphas.add(ring.color.a);
        }
        if (at == _release + AstrTime.f89 ~/ 2) {
          expect(ring.diameter,
              closeTo(AstrSize.markLarge + (AstrLayout.w233 - AstrSize.markLarge) * AstrCurves.orbitOut.transform(0.5), 0.01));
        }
      }
      for (int i = 1; i < diameters.length; i++) {
        expect(diameters[i], greaterThan(diameters[i - 1]), reason: 'grows outward');
        expect(alphas[i], lessThan(alphas[i - 1]), reason: 'falls along the Mag ladder');
      }
      expect(alphas.last, greaterThan(0));

      await clock.to(tester, _ringEnd - _edge);
      expect(_ring, findsOneWidget);
      await clock.to(tester, _ringEnd + _edge);
      expect(_ring, findsNothing, reason: 'not painted after 1344 ms');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the wordmark fades in at the release and the status after it, with the space laid out from the first frame',
        (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Preparing Astr')));
      final Offset firstFrame = tester.getTopLeft(find.text('Astr'));
      expect(_wordmarkFade(tester).opacity.value, 0);
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, 0);
      expect(firstFrame.dy - tester.getBottomLeft(_logoImage).dy, AstrSpace.f3 - AstrSpace.f21);

      await clock.to(tester, _release);
      expect(_wordmarkFade(tester).opacity.value, 0, reason: 'transparent before 504 ms');
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, 0);
      await clock.to(tester, _release + AstrTime.f55 ~/ 2);
      expect(_wordmarkFade(tester).opacity.value, closeTo(AstrCurves.orbitOut.transform(0.5), 0.001));
      await clock.to(tester, _release + AstrTime.f55); // 912
      expect(_wordmarkFade(tester).opacity.value, 1, reason: 'opaque at 912 ms');
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, 0, reason: 'the status starts after the wordmark');

      await clock.to(tester, _release + AstrTime.f55 + AstrTime.f55 ~/ 2);
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, closeTo(AstrCurves.orbitOut.transform(0.5), 0.001));
      await clock.to(tester, _intro - _edge * 400); // 1352 ms
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, 1);
      expect(tester.getTopLeft(find.text('Astr')), firstFrame, reason: 'nothing jumps');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the finished brand holds with the real status while the app is not ready', (WidgetTester tester) async {
      int finished = 0;
      int leaving = 0;
      await tester.pumpWidget(_startup(
          AstrStartup(logo: _logo, status: waiting, onLeaving: () => leaving++, onFinished: () => finished++)));
      await tester.pump(_intro + _edge);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text(waiting), findsOneWidget);
      expect(_statusFade(tester, waiting).opacity.value, 1);
      expect(_statusGivesWay(tester, waiting).opacity, 1);
      expect(_exitFade(tester).opacity.value, 1, reason: 'no exit without ready');
      expect(find.byType(AstrSpinner), findsNothing);
      expect(finished, 0);
      expect(leaving, 0);
    });

    // The exit follows the introduction: it starts on the first frame after
    // 1752 ms, and onLeaving is called as it starts and onFinished when the f55
    // fade has ended, no earlier than 2160 ms.
    testWidgets('a ready app exits after the introduction: onLeaving as it starts, the f55 fade on orbit in out, onFinished at 2160 ms',
        (WidgetTester tester) async {
      final _Clock clock = _Clock();
      int finished = 0;
      int leaving = 0;
      Widget build() => _startup(AstrStartup(
          logo: _logo, status: waiting, ready: true, onLeaving: () => leaving++, onFinished: () => finished++));
      await tester.pumpWidget(build());

      await clock.to(tester, _intro - _edge);
      expect(_exitFade(tester).opacity.value, 1, reason: 'the introduction has not ended');
      expect(leaving, 0);
      expect(finished, 0);

      await clock.to(tester, _intro + _edge); // the exit has just started
      expect(leaving, 1, reason: 'onLeaving as the exit starts');
      expect(_exitFade(tester).opacity.value, greaterThan(0.99));
      expect(finished, 0);

      await clock.to(tester, _intro + _edge + AstrTime.f55 ~/ 2);
      expect(_exitFade(tester).opacity.value, closeTo(1 - AstrCurves.orbitInOut.transform(0.5), 0.01), reason: 'orbit in out');
      expect(finished, 0);
      await clock.to(tester, _earliestEnd - _edge);
      expect(finished, 0, reason: 'not before 2160 ms');
      await clock.to(tester, _earliestEnd + _edge * 3);
      expect(_exitFade(tester).opacity.value, 0, reason: 'transparent at 2160 ms');
      expect(finished, 1);
      expect(leaving, 1);
      expect(_earliestEnd, const Duration(milliseconds: 2160));
      expect(_intro, const Duration(milliseconds: 1752));

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(build());
      await tester.pump(const Duration(seconds: 1));
      expect(finished, 1, reason: 'exactly once');
      expect(leaving, 1, reason: 'exactly once');
    });

    testWidgets('the status gives way when the app is ready, on orbit in over f55', (WidgetTester tester) async {
      Widget build({required bool ready}) => _startup(AstrStartup(logo: _logo, status: waiting, ready: ready));
      await tester.pumpWidget(build(ready: false));
      expect(_statusGivesWay(tester, waiting).opacity, 1);
      await tester.pumpWidget(build(ready: true));
      final AnimatedOpacity giving = _statusGivesWay(tester, waiting);
      expect(giving.opacity, 0);
      expect(giving.duration, AstrTime.f55);
      expect(giving.curve, AstrCurves.orbitIn);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('ready arriving during the introduction waits for its end', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      int finished = 0;
      int leaving = 0;
      Widget build({required bool ready}) => _startup(AstrStartup(
          logo: _logo, status: waiting, ready: ready, onLeaving: () => leaving++, onFinished: () => finished++));
      await tester.pumpWidget(build(ready: false));
      await clock.to(tester, _release);
      await tester.pumpWidget(build(ready: true));
      await clock.to(tester, _intro - _edge);
      expect(_exitFade(tester).opacity.value, 1);
      expect(finished, 0);
      expect(leaving, 0);
      await clock.to(tester, _intro + _edge); // the exit has just started
      expect(leaving, 1);
      await clock.to(tester, _earliestEnd + _edge * 4);
      expect(finished, 1);
    });

    testWidgets('ready arriving after the introduction starts the exit at that moment', (WidgetTester tester) async {
      int finished = 0;
      int leaving = 0;
      Widget build({required bool ready}) => _startup(AstrStartup(
          logo: _logo, status: waiting, ready: ready, onLeaving: () => leaving++, onFinished: () => finished++));
      await tester.pumpWidget(build(ready: false));
      await tester.pump(const Duration(seconds: 4));
      expect(finished, 0);
      expect(leaving, 0);
      expect(_exitFade(tester).opacity.value, 1);
      await tester.pumpWidget(build(ready: true));
      expect(leaving, 1, reason: 'onLeaving after the frame that made it ready');
      await tester.pump(AstrTime.f55 ~/ 2);
      expect(_exitFade(tester).opacity.value, inExclusiveRange(0, 1));
      expect(finished, 0);
      await tester.pump(AstrTime.f55 ~/ 2 + _edge * 3);
      expect(_exitFade(tester).opacity.value, 0);
      expect(finished, 1);
      expect(leaving, 1);
    });

    testWidgets('reduced motion shows the final brand at once with no ring', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Preparing Astr'), still: true));
      expect(_logoFade(tester).opacity.value, 1);
      expect(_logoScale(tester).scale.value, 1);
      expect(_wordmarkFade(tester).opacity.value, 1);
      expect(_statusFade(tester, 'Preparing Astr').opacity.value, 1);
      expect(_ring, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion with a ready app calls onLeaving and finishes on the next frame with no fade', (WidgetTester tester) async {
      int finished = 0;
      int leaving = 0;
      await tester.pumpWidget(_startup(
          AstrStartup(logo: _logo, status: waiting, ready: true, onLeaving: () => leaving++, onFinished: () => finished++),
          still: true));
      await tester.pump();
      expect(finished, 1);
      expect(leaving, 1);
      expect(_exitFade(tester).opacity.value, 1, reason: 'no fade under reduced motion');
      expect(_statusGivesWay(tester, waiting).duration, Duration.zero);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(finished, 1);
      expect(leaving, 1);
    });

    testWidgets('reduced motion waits for ready, then finishes', (WidgetTester tester) async {
      int finished = 0;
      Widget build({required bool ready}) =>
          _startup(AstrStartup(logo: _logo, ready: ready, onFinished: () => finished++), still: true);
      await tester.pumpWidget(build(ready: false));
      await tester.pump(const Duration(seconds: 3));
      expect(finished, 0);
      await tester.pumpWidget(build(ready: true));
      await tester.pump();
      expect(finished, 1);
    });

    testWidgets('status is controlled by the caller, never timed', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo), still: true));
      await tester.pump(const Duration(seconds: 30));
      expect(find.byType(Text), findsOneWidget, reason: 'only the wordmark: no invented status or percentage');

      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting), still: true));
      expect(find.text(waiting), findsOneWidget);
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Finding your location'), still: true));
      expect(find.text(waiting), findsNothing);
      expect(find.text('Finding your location'), findsOneWidget);
    });

    testWidgets('a critical failure replaces the busy status with the shared error status and Retry', (WidgetTester tester) async {
      int retries = 0;
      await tester.pumpWidget(_startup(
          AstrStartup(logo: _logo, status: waiting, failure: 'Astr couldn’t start. Try again.', onRetry: () => retries++),
          still: true));
      expect(find.byType(AstrStatus), findsOneWidget);
      final AstrStatus status = tester.widget<AstrStatus>(find.byType(AstrStatus));
      expect(status.kind, AstrStatusKind.error);
      expect(status.title, 'Astr couldn’t start. Try again.');
      expect(find.byType(AstrSpinner), findsNothing);
      expect(find.text(waiting), findsNothing);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);

      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, failure: 'Astr couldn’t start.'), still: true));
      expect(find.text('Retry'), findsNothing, reason: 'Retry only when the caller can recover');
    });

    testWidgets('a failure never exits, even when ready, in either motion mode', (WidgetTester tester) async {
      for (final bool still in <bool>[false, true]) {
        int finished = 0;
        int leaving = 0;
        await tester.pumpWidget(_startup(
            AstrStartup(
                logo: _logo,
                failure: 'Astr couldn’t start.',
                ready: true,
                onRetry: () {},
                onLeaving: () => leaving++,
                onFinished: () => finished++),
            still: still));
        await tester.pump(const Duration(seconds: 4));
        expect(finished, 0, reason: 'still: $still');
        expect(leaving, 0, reason: 'still: $still');
        expect(_exitFade(tester).opacity.value, 1, reason: 'still: $still');
        expect(find.byType(AstrStatus), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a failure that arrives mid-exit brings the screen back', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      int finished = 0;
      Widget build({String? failure}) =>
          _startup(AstrStartup(logo: _logo, ready: true, failure: failure, onFinished: () => finished++));
      await tester.pumpWidget(build());
      await clock.to(tester, _intro + _edge); // the exit has just started
      await clock.to(tester, _intro + _edge + AstrTime.f21);
      expect(_exitFade(tester).opacity.value, lessThan(1));
      await tester.pumpWidget(build(failure: 'Astr couldn’t start.'));
      await tester.pump(const Duration(seconds: 1));
      expect(_exitFade(tester).opacity.value, 1);
      expect(finished, 0);
    });

    testWidgets('the logo is decorative and the wordmark names the screen', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting), still: true));
      expect(find.bySemanticsLabel('Astr'), findsOneWidget);
      expect(tester.getSemantics(find.text('Astr')), containsSemantics(label: 'Astr', isHeader: true));
      expect(find.bySemanticsLabel(RegExp(waiting)), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the logo is the actual mark, never recoloured or rotated', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting)));
      for (int i = 0; i < 18; i++) {
        await tester.pump(AstrTime.f55 ~/ 2);
        expect(find.ancestor(of: _logoImage, matching: find.byType(ColorFiltered)), findsNothing);
        expect(find.ancestor(of: _logoImage, matching: find.byType(RotationTransition)), findsNothing);
        expect(tester.widget<Image>(_logoImage).color, isNull);
        expect(tester.widget<Image>(_logoImage).colorBlendMode, isNull);
      }
      expect(find.ancestor(of: find.text('Astr'), matching: find.byType(RotationTransition)), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the caller can remove startup before the introduction ends', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: waiting, ready: true)));
      await tester.pump(_release);
      await tester.pumpWidget(_startup(const SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a short screen at 200% text scrolls to the full message instead of clipping', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(377, 377);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const String message = 'Astr couldn’t start because the sky data on this device could not be opened. Try again.';
      await tester.pumpWidget(_startup(AstrStartup(logo: _logo, failure: message, onRetry: () {}), still: true, textScale: 2));
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      final Text text = _text(tester, message);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
      await tester.ensureVisible(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('Retry')).dy, lessThanOrEqualTo(tester.getSize(find.byType(Scaffold)).height));
    });

    testWidgets('the transparent mark ships as an asset', (WidgetTester tester) async {
      final ByteData bytes = (await tester.runAsync(() => rootBundle.load('assets/icons/astr/astr-mark.png')))!;
      expect(bytes.lengthInBytes, greaterThan(0));
    });
  });

  group('AstrStartupHandoff', () {
    const Key home = Key('home');
    const String waiting = 'Loading sky data';

    Widget handoff({bool ready = false, String? failure, VoidCallback? onFinished, bool still = false}) => _startup(
        AstrStartupHandoff(
            home: const SizedBox.expand(key: home),
            logo: _logo,
            status: waiting,
            failure: failure,
            ready: ready,
            onFinished: onFinished),
        still: still);

    final Finder scrim = find.byWidgetPredicate((Widget w) => w is ColoredBox && w.color == AstrRoles.fill);

    testWidgets('shows Home under the startup with no scrim and no loader until the exit starts', (WidgetTester tester) async {
      await tester.pumpWidget(handoff());
      await tester.pump(_intro + _edge);
      expect(find.byKey(home), findsOneWidget);
      expect(find.byType(AstrStartup), findsOneWidget);
      expect(scrim, findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
    });

    testWidgets('as the exit starts the Dialog scrim and the centred logo spinner fade in over f55 on orbit in out', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      int finished = 0;
      await tester.pumpWidget(handoff(ready: true, onFinished: () => finished++));
      await clock.to(tester, _intro + _edge); // onLeaving has run
      await tester.pump(); // the scrim is built
      expect(scrim, findsOneWidget, reason: 'the colour of the Dialog barrier');
      final AstrSpinner spinner = tester.widget<AstrSpinner>(find.byType(AstrSpinner));
      expect(spinner.shape, AstrSpinnerShape.logo);
      expect(spinner.logo, _logo);
      expect(tester.getCenter(find.byType(AstrSpinner)).dx, tester.getSize(find.byType(Scaffold)).width / 2);
      expect(tester.getCenter(find.byType(AstrSpinner)).dy, tester.getCenter(find.byKey(home)).dy);

      Opacity fade() => tester.widget<Opacity>(find.ancestor(of: scrim, matching: find.byType(Opacity)).first);
      expect(fade().opacity, 0);
      await clock.to(tester, _intro + _edge + AstrTime.f55 ~/ 2);
      expect(fade().opacity, closeTo(AstrCurves.orbitInOut.transform(0.5), 0.01));
      await clock.to(tester, _earliestEnd + _edge * 4);
      expect(fade().opacity, 1);

      // The startup is removed when it has finished; Home stays dimmed with the loader.
      expect(finished, 1);
      expect(find.byType(AstrStartup), findsNothing);
      expect(find.byKey(home), findsOneWidget);
      expect(scrim, findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the scrim is not a property of the spinner: it has none', (WidgetTester tester) async {
      await tester.pumpWidget(handoff(ready: true, still: true));
      await tester.pump();
      await tester.pump();
      expect(find.ancestor(of: find.byType(AstrSpinner), matching: scrim), findsOneWidget, reason: 'the hand-off composes it');
    });

    testWidgets('under reduced motion the dimmed Home and the still logo show at once', (WidgetTester tester) async {
      int finished = 0;
      await tester.pumpWidget(handoff(ready: true, onFinished: () => finished++, still: true));
      await tester.pump();
      await tester.pump();
      expect(finished, 1);
      expect(find.byType(AstrStartup), findsNothing);
      expect(scrim, findsOneWidget);
      expect(tester.widget<Opacity>(find.ancestor(of: scrim, matching: find.byType(Opacity)).first).opacity, 1);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a failure never leaves: no scrim, no loader', (WidgetTester tester) async {
      await tester.pumpWidget(handoff(ready: true, failure: 'Astr couldn’t start.'));
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(AstrStartup), findsOneWidget);
      expect(scrim, findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('AstrScreenHeader wrapTitle', () {
    testWidgets('shows every line of a long title instead of an ellipsis', (WidgetTester tester) async {
      const String long = 'International Space Station';
      await tester.pumpWidget(_host(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 320,
              child: AstrScreenHeader(title: long, wrapTitle: true, onBack: () {}, backIcon: Icons.arrow_back),
            ),
          ),
        ),
      )));

      final Text title = _text(tester, long);
      expect(title.maxLines, isNull);
      expect(title.overflow, isNull);
      expect(tester.takeException(), isNull);
      // The default still keeps two lines with an ellipsis.
      await tester.pumpWidget(_host(Scaffold(
        body: SizedBox(width: 320, child: AstrScreenHeader(title: long, onBack: () {}, backIcon: Icons.arrow_back)),
      )));
      final Text plain = _text(tester, long);
      expect(plain.maxLines, 2);
      expect(plain.overflow, TextOverflow.ellipsis);
    });
  });

  group('AstrSectionHeader', () {
    testWidgets('shows the label at labelSm and the trailing widget at the end', (WidgetTester tester) async {
      const Key trailing = Key('trailing');
      await tester.pumpWidget(_host(const Scaffold(
        body: SizedBox(
          width: AstrLayout.w377,
          child: AstrSectionHeader('DETAILS', trailing: SizedBox.square(key: trailing, dimension: AstrSpace.f21)),
        ),
      )));

      final Text label = _text(tester, 'DETAILS');
      expect(label.style, AstrText.labelSm);
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(tester.getTopRight(find.byKey(trailing)).dx, AstrLayout.w377);
      expect(tester.getTopLeft(find.text('DETAILS')).dx, 0);
    });

    testWidgets('wrap shows every line of a long label instead of an ellipsis', (WidgetTester tester) async {
      const String long = 'Position at selected time and a second line of words';
      await tester.pumpWidget(_host(const Scaffold(
        body: SizedBox(width: AstrSpace.f144, child: AstrSectionHeader(long, wrap: true)),
      )));

      final Text label = _text(tester, long);
      expect(label.maxLines, isNull);
      expect(label.overflow, isNull);
      expect(tester.getSize(find.text(long)).height, greaterThan(AstrText.labelSm.fontSize! * 2));
      expect(tester.takeException(), isNull);
    });
  });
}
