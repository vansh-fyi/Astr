// The screen frame (website/AGENTS.md, Colour roles and Proportion): the page
// ground is deep space 950, the system bars follow AstrTheme.overlay, content
// stays clear of the top bar and the nav bar, pull-to-refresh is drawn in the
// text role on ink, and a pushed screen's header has a 34 back tile with a 55
// hit area, a step-3 title and a muted subtitle. Section headers are small
// labels with an optional trailing widget. The startup composition (website
// components/screen.mdx, Startup) is the actual unmodified app icon and the
// Astr wordmark over the extinction sky, played as a short fixed introduction
// on fake time: the logo fades in over 300 ms, dips to the mark size and
// springs back with one overshoot while a ring pulses out from it, the wordmark
// fades in from 450 ms and the star and the real status show from 750 ms. The
// introduction ends at 1450 ms; the 300 ms exit starts only when it has run and
// the caller says ready, and a failure never exits. Reduced motion shows the
// final brand at once. It scrolls rather than clips at 200% text and short
// heights, and nothing timed drives its status or readiness.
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

/// The actual app icon the launcher uses (pubspec flutter_launcher_icons).
const AssetImage _logo = AssetImage('assets/favicon/Icon.png');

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

/// The fade that brings the star and the status in.
/// The nearest fade above the star is the implicit one that hides it once the app is ready; the next one is the
/// 750 ms fade-in.
FadeTransition _waitFade(WidgetTester tester) => tester.widget<FadeTransition>(
    find.ancestor(of: find.byType(AstrSpinner), matching: find.byType(FadeTransition)).at(1));

final Finder _ring = find.byWidgetPredicate((Widget w) => w is CustomPaint && w.painter is AstrStartupRingPainter);

AstrStartupRingPainter _ringPainter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_ring).painter! as AstrStartupRingPainter;

const Duration _ms150 = Duration(milliseconds: 150);

void main() {
  group('AstrScreen', () {
    testWidgets('paints the deep space 950 ground with the background behind everything', (WidgetTester tester) async {
      const Key sky = Key('sky');
      const Key content = Key('content');
      await tester.pumpWidget(_host(const AstrScreen(
        background: SizedBox.expand(key: sky),
        body: SizedBox.expand(key: content),
      )));

      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AstrColors.deepSpace[950]);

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
          actions: <Widget>[SizedBox.square(key: action, dimension: AstrSpace.f34)],
        ),
      )));

      expect(_text(tester, 'Seven nights').style, AstrText.body.copyWith(color: AstrRoles.muted));
      expect(find.byType(AstrGlassTile), findsNothing);
      final double screenRight = tester.getSize(find.byType(Scaffold)).width;
      expect(tester.getTopRight(find.byKey(action)).dx, screenRight - AstrSpace.f21);
      expect(tester.getTopLeft(find.byKey(action)).dx, greaterThan(tester.getTopRight(find.text('Forecast')).dx));
      expect(tester.getTopLeft(find.text('Forecast')).dx, AstrSpace.f21);
    });

    test('a back action needs a back icon', () {
      expect(() => AstrScreenHeader(title: 'Locations', onBack: () {}), throwsAssertionError);
    });
  });

  group('AstrStartup', () {
    testWidgets('the actual logo and the Astr wordmark sit over the extinction sky', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data'), still: true));

      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AstrColors.deepSpace[950]);
      final Finder sky = find.ancestor(
          of: find.byWidgetPredicate((Widget w) =>
              w is DecoratedBox && (w.decoration as BoxDecoration?)?.gradient == AstrGradients.extinction(AstrColors.deepSpace[300]!)),
          matching: find.byType(Opacity));
      expect(sky, findsOneWidget, reason: 'the deep space 300 extinction sky behind the brand');
      expect(tester.widget<Opacity>(sky).opacity, Mag.m3);

      expect(_logoImage, findsOneWidget);
      expect(tester.getSize(_logoImage), const Size.square(AstrSize.markLarge));
      expect(_text(tester, 'Astr').style, AstrText.display(4));
      expect(tester.getTopLeft(find.text('Astr')).dy - tester.getBottomLeft(_logoImage).dy, AstrSpace.f13);

      final Finder star = find.byType(AstrSpinner);
      expect(tester.widget<AstrSpinner>(star).shape, AstrSpinnerShape.star);
      expect(tester.getTopLeft(star).dy - tester.getBottomLeft(find.text('Astr')).dy, AstrSpace.f34);
      expect(_text(tester, 'Loading sky data').style, AstrText.body.copyWith(color: AstrRoles.muted));
      expect(tester.getTopLeft(find.text('Loading sky data')).dy - tester.getBottomLeft(star).dy, AstrSpace.f8);
      // Centred in the safe area.
      final double centre = tester.getSize(find.byType(Scaffold)).width / 2;
      expect(tester.getCenter(_logoImage).dx, centre);
      expect(tester.getCenter(star).dx, centre);
    });

    testWidgets('the logo fades in, dips to the mark size and springs back with one overshoot', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Finding your location')));
      expect(_logoFade(tester).opacity.value, 0);

      await tester.pump(_ms150);
      expect(_logoFade(tester).opacity.value, inExclusiveRange(0, 1));
      await tester.pump(_ms150); // 300
      expect(_logoFade(tester).opacity.value, 1);
      expect(_logoScale(tester).scale.value, 1);

      await tester.pump(_ms150); // 450: the tap, at the mark size
      expect(_logoScale(tester).scale.value, closeTo(AstrSize.mark / AstrSize.markLarge, 0.02));
      expect(_logoFade(tester).opacity.value, 1);

      double peak = 0;
      for (int ms = 450; ms < 1050; ms += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        peak = peak < _logoScale(tester).scale.value ? _logoScale(tester).scale.value : peak;
      }
      expect(peak, greaterThan(1), reason: 'one overshoot on the way back');
      expect(_logoScale(tester).scale.value, closeTo(1, 0.001)); // 1050
      await tester.pump(const Duration(milliseconds: 400)); // 1450
      expect(_logoScale(tester).scale.value, 1);
      // The logo box never changes size, so the layout never moves.
      expect(tester.getSize(_logoImage), const Size.square(AstrSize.markLarge));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the wordmark fades in from 450 ms with its space laid out from the first frame', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Preparing Astr')));
      final Offset firstFrame = tester.getTopLeft(find.text('Astr'));
      expect(_wordmarkFade(tester).opacity.value, 0);
      expect(firstFrame.dy - tester.getBottomLeft(_logoImage).dy, AstrSpace.f13);

      await tester.pump(const Duration(milliseconds: 450));
      expect(_wordmarkFade(tester).opacity.value, 0);
      await tester.pump(_ms150);
      expect(_wordmarkFade(tester).opacity.value, inExclusiveRange(0, 1));
      await tester.pump(_ms150); // 750
      expect(_wordmarkFade(tester).opacity.value, 1);
      expect(tester.getTopLeft(find.text('Astr')), firstFrame, reason: 'nothing jumps');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a deep space ring pulses out of the logo between 450 and 1450 ms', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data')));
      await tester.pump(const Duration(milliseconds: 440));
      expect(_ring, findsNothing, reason: 'the tap has not happened yet');

      final List<double> diameters = <double>[];
      final List<double> alphas = <double>[];
      for (int ms = 440; ms < 1440; ms += 100) {
        await tester.pump(const Duration(milliseconds: 100));
        final AstrStartupRingPainter ring = _ringPainter(tester);
        diameters.add(ring.diameter);
        alphas.add(ring.color.a);
        expect(ring.strokeWidth, AstrSpace.f2);
        expect(ring.color.withValues(alpha: 1), AstrRoles.accent, reason: 'the accent, never recoloured by hue');
        expect(ring.diameter, inInclusiveRange(AstrSize.markLarge, AstrLayout.w233));
      }
      expect(diameters.first, greaterThanOrEqualTo(AstrSize.markLarge));
      for (int i = 1; i < diameters.length; i++) {
        expect(diameters[i], greaterThan(diameters[i - 1]), reason: 'grows outward');
        expect(alphas[i], lessThan(alphas[i - 1]), reason: 'fades along the Mag ladder');
      }
      expect(alphas.first, lessThanOrEqualTo(Mag.m2));
      expect(alphas.last, greaterThan(0));

      await tester.pump(const Duration(milliseconds: 20)); // 1460
      expect(_ring, findsNothing, reason: 'not painted after 1450 ms');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the star and the status show from 750 ms and hold while the app is not ready', (WidgetTester tester) async {
      int finished = 0;
      await tester.pumpWidget(_startup(AstrStartup(logo: _logo, status: 'Loading sky data', onFinished: () => finished++)));
      expect(_waitFade(tester).opacity.value, 0);
      await tester.pump(const Duration(milliseconds: 750));
      expect(_waitFade(tester).opacity.value, 0);
      await tester.pump(const Duration(milliseconds: 300)); // 1050
      expect(_waitFade(tester).opacity.value, 1);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Loading sky data'), findsOneWidget, reason: 'the finished brand holds with the real status');
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(_exitFade(tester).opacity.value, 1, reason: 'no exit without ready');
      expect(finished, 0);
    });

    // The fake clock puts the controllers' start within a millisecond of the first frame, so the exit boundaries are
    // asserted with a few milliseconds of room either side, and the callback follows the last frame of the fade.
    testWidgets('ready from the first frame still waits for the introduction, then fades out and finishes once at 1750 ms',
        (WidgetTester tester) async {
      int finished = 0;
      Widget build() => _startup(AstrStartup(logo: _logo, status: 'Loading sky data', ready: true, onFinished: () => finished++));
      await tester.pumpWidget(build());

      await tester.pump(const Duration(milliseconds: 1445));
      expect(_exitFade(tester).opacity.value, 1, reason: 'the introduction has not ended');
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 10)); // 1455: the exit has just started
      expect(_exitFade(tester).opacity.value, greaterThan(0.9));
      await tester.pump(const Duration(milliseconds: 145)); // 1600
      expect(_exitFade(tester).opacity.value, inExclusiveRange(0, 1));
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 145)); // 1745
      expect(finished, 0, reason: 'not before 1750 ms');
      await tester.pump(const Duration(milliseconds: 20)); // 1765
      expect(_exitFade(tester).opacity.value, 0);
      expect(finished, 1);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(build());
      await tester.pump(const Duration(seconds: 1));
      expect(finished, 1, reason: 'exactly once');
    });

    testWidgets('ready arriving during the introduction waits for its end', (WidgetTester tester) async {
      int finished = 0;
      Widget build({required bool ready}) =>
          _startup(AstrStartup(logo: _logo, status: 'Loading sky data', ready: ready, onFinished: () => finished++));
      await tester.pumpWidget(build(ready: false));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(build(ready: true));
      await tester.pump(const Duration(milliseconds: 845)); // 1445
      expect(_exitFade(tester).opacity.value, 1);
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 10)); // 1455: the exit has just started
      await tester.pump(const Duration(milliseconds: 310)); // 1765
      expect(finished, 1);
    });

    testWidgets('ready arriving after the introduction starts the exit at that moment', (WidgetTester tester) async {
      int finished = 0;
      Widget build({required bool ready}) =>
          _startup(AstrStartup(logo: _logo, status: 'Loading sky data', ready: ready, onFinished: () => finished++));
      await tester.pumpWidget(build(ready: false));
      await tester.pump(const Duration(seconds: 4));
      expect(finished, 0);
      expect(_exitFade(tester).opacity.value, 1);
      await tester.pumpWidget(build(ready: true));
      await tester.pump(_ms150);
      expect(_exitFade(tester).opacity.value, inExclusiveRange(0, 1));
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 170));
      expect(_exitFade(tester).opacity.value, 0);
      expect(finished, 1);
    });

    testWidgets('reduced motion shows the final brand at once with no ring and holds the star', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Preparing Astr'), still: true));
      expect(_logoFade(tester).opacity.value, 1);
      expect(_logoScale(tester).scale.value, 1);
      expect(_wordmarkFade(tester).opacity.value, 1);
      expect(_waitFade(tester).opacity.value, 1);
      expect(_ring, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion with a ready app finishes on the next frame with no fade', (WidgetTester tester) async {
      int finished = 0;
      await tester.pumpWidget(_startup(AstrStartup(logo: _logo, status: 'Loading sky data', ready: true, onFinished: () => finished++), still: true));
      await tester.pump();
      expect(finished, 1);
      expect(_exitFade(tester).opacity.value, 1, reason: 'no fade under reduced motion');
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(finished, 1);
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
      expect(find.byType(AstrSpinner), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(find.byType(Text), findsOneWidget, reason: 'only the wordmark: no invented status or percentage');

      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data'), still: true));
      expect(find.text('Loading sky data'), findsOneWidget);
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Finding your location'), still: true));
      expect(find.text('Loading sky data'), findsNothing);
      expect(find.text('Finding your location'), findsOneWidget);
    });

    testWidgets('a critical failure replaces the busy status with the shared error status and Retry', (WidgetTester tester) async {
      int retries = 0;
      await tester.pumpWidget(_startup(
          AstrStartup(logo: _logo, status: 'Loading sky data', failure: 'Astr couldn’t start. Try again.', onRetry: () => retries++),
          still: true));
      expect(find.byType(AstrStatus), findsOneWidget);
      final AstrStatus status = tester.widget<AstrStatus>(find.byType(AstrStatus));
      expect(status.kind, AstrStatusKind.error);
      expect(status.title, 'Astr couldn’t start. Try again.');
      expect(find.byType(AstrSpinner), findsNothing);
      expect(find.text('Loading sky data'), findsNothing);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);

      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, failure: 'Astr couldn’t start.'), still: true));
      expect(find.text('Retry'), findsNothing, reason: 'Retry only when the caller can recover');
    });

    testWidgets('a failure never exits, even when ready, in either motion mode', (WidgetTester tester) async {
      for (final bool still in <bool>[false, true]) {
        int finished = 0;
        await tester.pumpWidget(_startup(
            AstrStartup(logo: _logo, failure: 'Astr couldn’t start.', ready: true, onRetry: () {}, onFinished: () => finished++),
            still: still));
        await tester.pump(const Duration(seconds: 4));
        expect(finished, 0, reason: 'still: $still');
        expect(_exitFade(tester).opacity.value, 1, reason: 'still: $still');
        expect(find.byType(AstrStatus), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a failure that arrives mid-exit brings the screen back', (WidgetTester tester) async {
      int finished = 0;
      Widget build({String? failure}) =>
          _startup(AstrStartup(logo: _logo, ready: true, failure: failure, onFinished: () => finished++));
      await tester.pumpWidget(build());
      await tester.pump(const Duration(milliseconds: 1455)); // the exit has just started
      await tester.pump(_ms150);
      expect(_exitFade(tester).opacity.value, lessThan(1));
      await tester.pumpWidget(build(failure: 'Astr couldn’t start.'));
      await tester.pump(const Duration(seconds: 1));
      expect(_exitFade(tester).opacity.value, 1);
      expect(finished, 0);
    });

    testWidgets('the logo is decorative and the wordmark names the screen', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data'), still: true));
      expect(find.bySemanticsLabel('Astr'), findsOneWidget);
      expect(tester.getSemantics(find.text('Astr')), containsSemantics(label: 'Astr', isHeader: true));
      expect(find.bySemanticsLabel(RegExp('Loading sky data')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the logo is the actual icon, never recoloured or rotated', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data')));
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.ancestor(of: _logoImage, matching: find.byType(ColorFiltered)), findsNothing);
        expect(find.ancestor(of: _logoImage, matching: find.byType(RotationTransition)), findsNothing);
        expect(tester.widget<Image>(_logoImage).color, isNull);
        expect(tester.widget<Image>(_logoImage).colorBlendMode, isNull);
      }
      expect(find.ancestor(of: find.text('Astr'), matching: find.byType(RotationTransition)), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the caller can remove startup before the introduction ends', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data', ready: true)));
      await tester.pump(const Duration(milliseconds: 600));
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

    testWidgets('the actual launcher icon ships as an asset', (WidgetTester tester) async {
      final ByteData bytes = (await tester.runAsync(() => rootBundle.load('assets/favicon/Icon.png')))!;
      expect(bytes.lengthInBytes, greaterThan(0));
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
  });
}
