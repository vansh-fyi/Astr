import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child, {bool still = false}) => MaterialApp(
      theme: AstrTheme.dark,
      home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(body: Center(child: child))),
    );

void main() {
  group('AstrStatus', () {
    testWidgets('loading shows its title and a spinner', (tester) async {
      await tester.pumpWidget(host(const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading objects')));
      expect(find.text('Loading objects'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('!'), findsNothing);
    });
    testWidgets('error names its meaning and shows detail', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(const AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Could not load',
          detail: 'Offline')));
      expect(find.text('Could not load'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.bySemanticsLabel('Error'), findsOneWidget);
      expect(tester.widget<Text>(find.text('!')).style!.color, AstrRoles.error);
      handle.dispose();
    });
    for (final kind in [
      AstrStatusKind.empty,
      AstrStatusKind.offline,
      AstrStatusKind.unavailable
    ]) {
      testWidgets('$kind is a normal muted state', (tester) async {
        await tester.pumpWidget(host(AstrStatus(
            kind: kind, title: 'No objects', detail: 'Try another night')));
        expect(find.text('No objects'), findsOneWidget);
        expect(find.text('Try another night'), findsOneWidget);
        expect(find.text('!'), findsNothing);
        expect(find.byType(AstrSpinner), findsNothing);
        expect(tester.widget<Text>(find.text('No objects')).style!.color,
            AstrRoles.muted);
      });
    }
    testWidgets('Retry calls its action, including the compact hit margin',
        (tester) async {
      int presses = 0;
      await tester.pumpWidget(host(AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Could not load',
          actionLabel: 'Retry',
          onAction: () => presses++)));
      final button =
          tester.widget<AstrGlassButton>(find.byType(AstrGlassButton));
      expect(button.compact, isTrue);
      expect(button.variant, AstrButtonVariant.glass);
      await tester.tap(find.text('Retry'));
      expect(presses, 1);
      final target = find.widgetWithText(AstrHitTarget, 'Retry');
      expect(tester.getSize(target).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      await tester.tapAt(tester.getTopLeft(target) +
          const Offset(AstrSpace.f21, AstrSpace.f3));
      expect(presses, 2);
    });
  });
  group('AstrToast', () {
    testWidgets(
        'red mode: error has a mark and Error semantics; info has neither',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
          host(const Column(mainAxisSize: MainAxisSize.min, children: [
        AstrToast(message: 'Saved'),
        AstrToast(message: 'Could not save', kind: AstrToastKind.error),
      ])));
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Could not save'), findsOneWidget);
      expect(find.text('!'), findsOneWidget);
      expect(find.bySemanticsLabel('Error'), findsOneWidget);
      handle.dispose();
    });
    testWidgets('root overlay announces one toast, replaces it and expires',
        (tester) async {
      late BuildContext c;
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(Builder(builder: (context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'Location updated',
          duration: const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Location updated'), findsOneWidget);
      expect(tester.getSemantics(find.byType(AstrToast)),
          containsSemantics(isLiveRegion: true, label: 'Location updated'));
      expect(tester.getRect(find.byType(AstrToast)).bottom,
          closeTo(600 - AstrNavBar.height - AstrSpace.f34, 0.01));
      expect(tester.getSize(find.byType(AstrToast)).width,
          lessThanOrEqualTo(AstrLayout.w377));
      showAstrToast(c, 'Saved', duration: const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Location updated'), findsNothing);
      expect(find.byType(AstrToast), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AstrToast), findsNothing);
      handle.dispose();
    });
    testWidgets('tap dismisses; reduced motion has no slide', (tester) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (context) {
        c = context;
        return const SizedBox.shrink();
      }), still: true));
      showAstrToast(c, 'Saved');
      await tester.pump();
      expect(find.byType(SlideTransition), findsNothing);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved'));
      await tester.pump();
      expect(find.byType(AstrToast), findsNothing);
    });
  });
}
