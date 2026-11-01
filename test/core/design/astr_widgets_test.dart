// The small public parts of the documented cards: AstrSpinner
// (`.app-spinner`), AstrPill (`.app-zone-pill`, `.is-quiet`) and
// AstrRatingBars (`.app-rating`), and the visibility card that is built from
// them. See website/content/components/visibility-card.mdx.
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
    final Finder icon = find.byIcon(CupertinoIcons.info_circle);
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
    expect(await measure(AstrCloudBarState.error), data,
        reason: 'disabled Retry must keep the same inline geometry');
    expect(tester.widget<Text>(find.text('Weather unavailable')).style!.color,
        AstrRoles.muted);
    expect(
        tester.widget<Text>(find.text('Retry')).style!.color, AstrRoles.text);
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

  group('AstrSpinner', () {
    testWidgets('a 13 ring named Loading', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrSpinner()));
      expect(tester.getSize(find.byType(AstrSpinner)),
          const Size.square(AstrSpace.f13));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(
          tester
              .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator))
              .value,
          isNull);
      semantics.dispose();
    });

    testWidgets('holds still under reduced motion',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrSpinner(), still: true));
      expect(
          tester
              .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator))
              .value,
          isNotNull);
      // A determinate ring does not animate, so the frames settle.
      await tester.pumpAndSettle();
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
}
