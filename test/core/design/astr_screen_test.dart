// The screen frame (website/AGENTS.md, Colour roles and Proportion): the page
// ground is deep space 950, the system bars follow AstrTheme.overlay, content
// stays clear of the top bar and the nav bar, pull-to-refresh is drawn in the
// text role on ink, and a pushed screen's header has a 34 back tile with a 55
// hit area, a step-3 title and a muted subtitle. Section headers are small
// labels with an optional trailing widget. The startup composition (S1,
// D-12-D-14) is the actual unmodified app icon at 89 and the Astr wordmark at
// display(4), fading in together over 300 ms, over the extinction sky; then the
// separate turning star with the caller's real-work status, or the critical
// failure with Retry. It scrolls rather than clips at 200% text and short
// heights, and nothing timed drives its status or readiness.
import 'dart:typed_data';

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

/// The fade that carries the logo and the wordmark.
FadeTransition _brandFade(WidgetTester tester) {
  final Finder fade = find.ancestor(
      of: find.text('Astr'), matching: find.descendant(of: find.byType(AstrStartup), matching: find.byType(FadeTransition)));
  expect(fade, findsWidgets, reason: 'the logo and the wordmark fade in');
  return tester.widget<FadeTransition>(fade.first);
}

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

      final Finder logo = find.byWidgetPredicate((Widget w) => w is Image && w.image == _logo);
      expect(logo, findsOneWidget);
      expect(tester.getSize(logo), const Size.square(AstrSize.markLarge));
      expect(_text(tester, 'Astr').style, AstrText.display(4));
      expect(tester.getTopLeft(find.text('Astr')).dy - tester.getBottomLeft(logo).dy, AstrSpace.f13);

      final Finder star = find.byType(AstrSpinner);
      expect(tester.widget<AstrSpinner>(star).shape, AstrSpinnerShape.star);
      expect(tester.getTopLeft(star).dy - tester.getBottomLeft(find.text('Astr')).dy, AstrSpace.f34);
      expect(_text(tester, 'Loading sky data').style, AstrText.body.copyWith(color: AstrRoles.muted));
      expect(tester.getTopLeft(find.text('Loading sky data')).dy - tester.getBottomLeft(star).dy, AstrSpace.f8);
      // Centred in the safe area.
      final double centre = tester.getSize(find.byType(Scaffold)).width / 2;
      expect(tester.getCenter(logo).dx, centre);
      expect(tester.getCenter(star).dx, centre);
    });

    testWidgets('the logo and the name fade in together over 300 ms; only the star turns', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Finding your location')));
      final FadeTransition fade = _brandFade(tester);
      expect(find.descendant(of: find.byWidget(fade), matching: find.byWidgetPredicate((Widget w) => w is Image && w.image == _logo)),
          findsOneWidget);
      expect(find.descendant(of: find.byWidget(fade), matching: find.byType(AstrSpinner)), findsNothing);
      expect(find.ancestor(of: find.text('Astr'), matching: find.byType(RotationTransition)), findsNothing);
      expect(fade.opacity.value, 0);
      await tester.pump(const Duration(milliseconds: 150));
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 150));
      expect(fade.opacity.value, 1);
      expect(find.text('Finding your location'), findsOneWidget);
    });

    testWidgets('reduced motion shows the final brand at once and holds the star', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Preparing Astr'), still: true));
      expect(_brandFade(tester).opacity.value, 1);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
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

    testWidgets('the logo is decorative and the wordmark names the screen', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data'), still: true));
      expect(find.bySemanticsLabel('Astr'), findsOneWidget);
      expect(tester.getSemantics(find.text('Astr')), containsSemantics(label: 'Astr', isHeader: true));
      expect(find.bySemanticsLabel(RegExp('Loading sky data')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the caller can remove startup before the fade ends', (WidgetTester tester) async {
      await tester.pumpWidget(_startup(const AstrStartup(logo: _logo, status: 'Loading sky data')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(_startup(const SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 1));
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
