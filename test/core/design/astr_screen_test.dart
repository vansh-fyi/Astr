// The screen frame (website/AGENTS.md, Colour roles and Proportion): the page
// ground is deep space 950, the system bars follow AstrTheme.overlay, content
// stays clear of the top bar and the nav bar, pull-to-refresh is drawn in the
// text role on ink, and a pushed screen's header has a 34 back tile with a 55
// hit area, a step-3 title and a muted subtitle. Section headers are small
// labels with an optional trailing widget.
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_theme.dart';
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
