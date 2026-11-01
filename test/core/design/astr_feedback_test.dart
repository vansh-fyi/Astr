import 'dart:async';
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
  group('AstrSheet', () {
    Future<void> open(WidgetTester tester,
        {bool expand = true, bool many = false}) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      unawaited(showAstrSheet<void>(
          context: c,
          builder: (BuildContext context) => AstrSheet(
                title: 'Atmospherics',
                subtitle: 'Tonight',
                closeIcon: Icons.close,
                onClose: () => Navigator.pop(context),
                trailing: const <Widget>[Text('Updated')],
                expand: expand,
                children: <Widget>[
                  for (int i = 0; i < (many ? 21 : 1); i++)
                    SizedBox(height: AstrSpace.f55, child: Text('Row $i'))
                ],
              )));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'opens on the fill barrier with title, subtitle, trailing and close hit area',
        (WidgetTester tester) async {
      await open(tester);
      expect(find.text('Atmospherics'), findsOneWidget);
      expect(find.text('Tonight'), findsOneWidget);
      expect(find.text('Updated'), findsOneWidget);
      expect(tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
          AstrRoles.fill);
      final Finder target = find.byType(AstrHitTarget);
      expect(tester.getSize(target).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      await tester.tapAt(tester.getTopLeft(target) +
          const Offset(AstrSpace.f21, AstrSpace.f3));
      await tester.pumpAndSettle();
      expect(find.byType(AstrSheet), findsNothing);
    });
    testWidgets('expanding sheet starts at major and snaps at minor and major',
        (WidgetTester tester) async {
      await open(tester, many: true);
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      final DraggableScrollableSheet sheet =
          tester.widget<DraggableScrollableSheet>(
              find.byType(DraggableScrollableSheet));
      expect(sheet.initialChildSize, AstrLayout.major);
      expect(sheet.minChildSize, AstrLayout.minor);
      expect(sheet.maxChildSize, AstrLayout.major);
      expect(sheet.snap, isTrue);
      expect(sheet.snapSizes, <double>[AstrLayout.minor, AstrLayout.major]);
      expect(tester.getSize(find.byType(ClipRRect).last).height,
          closeTo(600 * AstrLayout.major, 0.01));
      await tester.drag(find.byType(ListView), const Offset(0, AstrSpace.f144));
      await tester.pumpAndSettle();
      expect(find.byType(AstrSheet), findsOneWidget);
      expect(tester.getSize(find.byType(ClipRRect).last).height,
          closeTo(600 * AstrLayout.minor, 0.01));
    });
    testWidgets('content-fit sheet stays short and caps overflowing content',
        (WidgetTester tester) async {
      await open(tester, expand: false);
      expect(find.text('Row 0'), findsOneWidget);
      expect(find.byType(DraggableScrollableSheet), findsNothing);
      expect(tester.getSize(find.byType(AstrSheet)).height,
          lessThan(600 * AstrLayout.major));
      await tester.tapAt(const Offset(AstrSpace.f21, AstrSpace.f21));
      await tester.pumpAndSettle();
      await open(tester, expand: false, many: true);
      expect(tester.getSize(find.byType(AstrSheet)).height,
          closeTo(600 * AstrLayout.major, 0.01));
      await tester.drag(find.byType(SingleChildScrollView),
          const Offset(0, -AstrSpace.f144 * AstrSpace.f13));
      await tester.pumpAndSettle();
      expect(find.text('Row 20').hitTestable(), findsOneWidget);
    });
    testWidgets('overflow scrolls with the draggable controller',
        (WidgetTester tester) async {
      await open(tester, many: true);
      expect(find.text('Row 0'), findsOneWidget);
      await tester.drag(find.byType(ListView),
          const Offset(0, -AstrSpace.f144 * AstrSpace.f13));
      await tester.pumpAndSettle();
      expect(find.text('Row 20').hitTestable(), findsOneWidget);
    });
  });
  group('AstrDialog', () {
    testWidgets('recovery dialog uses the readable s2 heading',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox.shrink();
      })));
      final Future<bool> result = showAstrDialog(
          context: context,
          title: 'Location services are off',
          message: 'Turn on location services in your device settings.',
          confirmLabel: 'Understood',
          cancelLabel: 'Ignore');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('Location services are off')).style,
          AstrText.display(2));
      await tester.tap(find.text('Understood'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });
    for (final String action in <String>['Delete', 'Cancel', 'Barrier']) {
      testWidgets('$action returns ${action == 'Delete'}',
          (WidgetTester tester) async {
        late BuildContext c;
        await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
          c = context;
          return const SizedBox.shrink();
        })));
        final Future<bool> result = showAstrDialog(
            context: c,
            title: 'Delete Paris?',
            message: 'Remove this place.',
            confirmLabel: 'Delete',
            confirmTone: AstrTone.oxygenAirglow);
        await tester.pumpAndSettle();
        expect(find.text('Delete Paris?'), findsOneWidget);
        expect(find.text('Remove this place.'), findsOneWidget);
        expect(tester.getSize(find.byType(AstrDialog)).width,
            lessThanOrEqualTo(AstrLayout.w377));
        final AstrGlassButton confirm = tester.widget<AstrGlassButton>(
            find.widgetWithText(AstrGlassButton, 'Delete'));
        final AstrGlassButton cancel = tester.widget<AstrGlassButton>(
            find.widgetWithText(AstrGlassButton, 'Cancel'));
        expect(confirm.variant, AstrButtonVariant.filled);
        expect(confirm.tone, AstrTone.oxygenAirglow);
        expect(cancel.variant, AstrButtonVariant.glass);
        expect(
            tester
                .getSize(find.widgetWithText(AstrGlassButton, 'Delete'))
                .height,
            AstrSize.control);
        expect(
            tester
                .getSize(find.widgetWithText(AstrGlassButton, 'Cancel'))
                .height,
            AstrSize.control);
        if (action == 'Barrier') {
          await tester.tapAt(const Offset(AstrSpace.f21, AstrSpace.f21));
        } else {
          await tester.tap(find.text(action));
        }
        await tester.pumpAndSettle();
        expect(await result, action == 'Delete');
      });
    }
  });
  group('AstrStatus', () {
    testWidgets('loading shows its title and a spinner',
        (WidgetTester tester) async {
      await tester.pumpWidget(host(const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading objects')));
      expect(find.text('Loading objects'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('!'), findsNothing);
    });
    testWidgets('error names its meaning and shows detail',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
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
    for (final AstrStatusKind kind in <AstrStatusKind>[
      AstrStatusKind.empty,
      AstrStatusKind.offline,
      AstrStatusKind.unavailable
    ]) {
      testWidgets('$kind is a normal muted state', (WidgetTester tester) async {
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
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(host(AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Could not load',
          actionLabel: 'Retry',
          onAction: () => presses++)));
      final AstrGlassButton button =
          tester.widget<AstrGlassButton>(find.byType(AstrGlassButton));
      expect(button.compact, isTrue);
      expect(button.variant, AstrButtonVariant.glass);
      await tester.tap(find.text('Retry'));
      expect(presses, 1);
      final Finder target = find.widgetWithText(AstrHitTarget, 'Retry');
      expect(tester.getSize(target).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      await tester.tapAt(tester.getTopLeft(target) +
          const Offset(AstrSpace.f21, AstrSpace.f3));
      expect(presses, 2);
    });
  });
  group('AstrToast', () {
    testWidgets('info expires at 3 seconds; error lasts 5 and announces Error',
        (WidgetTester tester) async {
      late BuildContext c;
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'Saved');
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AstrToast), findsNothing);
      showAstrToast(c, 'Could not save', kind: AstrToastKind.error);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('!'), findsOneWidget);
      expect(
          tester.getSemantics(find.byType(AstrToast)),
          containsSemantics(
              isLiveRegion: true, label: 'Error: Could not save'));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(AstrToast), findsNothing);
      handle.dispose();
    });
    testWidgets('overlay teardown cancels toast timers',
        (WidgetTester tester) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'Saved');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
    testWidgets(
        'red mode: error has a mark and Error semantics; info has neither',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
          host(const Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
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
        (WidgetTester tester) async {
      late BuildContext c;
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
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
    testWidgets('tap dismisses; reduced motion has no slide',
        (WidgetTester tester) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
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
