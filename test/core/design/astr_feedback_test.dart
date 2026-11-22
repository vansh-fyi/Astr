import 'dart:async';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child, {bool still = false}) => MaterialApp(
      theme: AstrTheme.dark,
      home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(body: Center(child: child))),
    );

/// The tall share (layout.mdx, the golden section): major times one plus minor.
const double tall = AstrLayout.major + AstrLayout.major * AstrLayout.minor;

void main() {
  group('AstrSheet', () {
    Future<void> open(WidgetTester tester,
        {bool expand = true,
        bool many = false,
        Widget? footer,
        VoidCallback? onRefresh}) async {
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
                trailing: onRefresh == null
                    ? const <Widget>[Text('Updated')]
                    : <Widget>[
                        AstrGlassTile(
                            icon: Icons.refresh,
                            label: 'Refresh',
                            tone: AstrTone.spaceGrey,
                            size: AstrTileSize.sm,
                            onPressed: onRefresh)
                      ],
                expand: expand,
                footer: footer,
                children: <Widget>[
                  for (int i = 0; i < (many ? 21 : 1); i++)
                    SizedBox(height: AstrSpace.f55, child: Text('Row $i'))
                ],
              )));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'opens on the fill barrier with title, subtitle and trailing, and the Close tile closes it',
        (WidgetTester tester) async {
      await open(tester);
      expect(find.text('Atmospherics'), findsOneWidget);
      expect(find.text('Tonight'), findsOneWidget);
      expect(find.text('Updated'), findsOneWidget);
      expect(tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
          AstrRoles.fill);
      final Finder close = find.byWidgetPredicate(
          (Widget w) => w is AstrGlassTile && w.label == 'Close');
      expect(close, findsOneWidget);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(AstrSheet), findsNothing);
    });
    // The header tiles (owner decision, H1W-12): f3 apart, space grey, drawn
    // 34 with no hit-target wrapper. The missing 55 hit margin is reported as
    // open question OQ-11 against the 55 rule, so it is asserted as it is.
    testWidgets(
        'header tiles: the trailing tile and Close sit f3 apart, Close is space grey and 34, no hit target',
        (WidgetTester tester) async {
      int refreshes = 0;
      await open(tester, onRefresh: () => refreshes++);
      final Finder sheet = find.byType(AstrSheet);
      expect(find.descendant(of: sheet, matching: find.byType(AstrHitTarget)),
          findsNothing);

      final Finder close = find.byWidgetPredicate(
          (Widget w) => w is AstrGlassTile && w.label == 'Close');
      final Finder refresh = find.byWidgetPredicate(
          (Widget w) => w is AstrGlassTile && w.label == 'Refresh');
      expect(close, findsOneWidget);
      expect(refresh, findsOneWidget);
      final AstrGlassTile closeTile = tester.widget<AstrGlassTile>(close);
      expect(closeTile.tone, AstrTone.spaceGrey);
      expect(closeTile.size, AstrTileSize.sm);
      expect(tester.getSize(close),
          Size.square(AstrTileSize.sm.edge));
      expect(tester.getSize(refresh), Size.square(AstrTileSize.sm.edge));

      // One row: the same top, the Close tile after the trailing tile, f3 apart.
      expect(tester.getTopLeft(close).dy, tester.getTopLeft(refresh).dy);
      expect(tester.getTopLeft(close).dx - tester.getTopRight(refresh).dx,
          AstrSpace.f3);

      // The tap area is the tile itself: just outside its edge nothing fires.
      await tester.tapAt(tester.getTopRight(refresh) + const Offset(AstrSpace.f2, 0) +
          const Offset(0, AstrSpace.f8));
      await tester.pumpAndSettle();
      expect(refreshes, 0);
      expect(find.byType(AstrSheet), findsOneWidget);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(refreshes, 1);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(AstrSheet), findsNothing);
    });
    testWidgets(
        'expanding sheet opens at the tall share and snaps at minor, major and tall',
        (WidgetTester tester) async {
      await open(tester, many: true);
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      final DraggableScrollableSheet sheet =
          tester.widget<DraggableScrollableSheet>(
              find.byType(DraggableScrollableSheet));
      expect(sheet.initialChildSize, tall);
      expect(sheet.minChildSize, AstrLayout.minor);
      expect(sheet.maxChildSize, tall);
      expect(sheet.snap, isTrue);
      expect(sheet.snapSizes, <double>[AstrLayout.minor, AstrLayout.major, tall]);
      final double opened = tester.getSize(find.byType(ClipRRect).last).height;
      expect(opened, closeTo(600 * tall, 0.01));
      // At least one third taller than the major share alone.
      expect(opened, greaterThanOrEqualTo(600 * AstrLayout.major * 4 / 3));
      await tester.drag(find.byType(ListView), const Offset(0, AstrSpace.f144));
      await tester.pumpAndSettle();
      expect(find.byType(AstrSheet), findsOneWidget);
      expect(tester.getSize(find.byType(ClipRRect).last).height,
          closeTo(600 * AstrLayout.major, 0.01));
      await tester.drag(find.byType(ListView), const Offset(0, AstrSpace.f144));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ClipRRect).last).height,
          closeTo(600 * AstrLayout.minor, 0.01));
    });
    testWidgets('content-fit sheet stays short and caps overflowing content at the tall share',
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
          closeTo(600 * tall, 0.01));
      await tester.drag(find.byType(SingleChildScrollView),
          const Offset(0, -AstrSpace.f144 * AstrSpace.f13));
      await tester.pumpAndSettle();
      expect(find.text('Row 20').hitTestable(), findsOneWidget);
    });
    testWidgets('a footer stays fixed while the expanding list scrolls',
        (WidgetTester tester) async {
      await open(tester,
          many: true, footer: const SizedBox(height: AstrSize.control, child: Text('Footer actions')));
      final Offset before = tester.getTopLeft(find.text('Footer actions'));
      final Rect sheet = tester.getRect(find.byType(ClipRRect).last);
      // Side padding f21, bottom f34 under the footer, sheet bottom at the screen edge.
      expect(before.dx, sheet.left + AstrSpace.f21);
      expect(sheet.bottom - tester.getBottomLeft(find.text('Footer actions')).dy,
          greaterThanOrEqualTo(AstrSpace.f34));
      await tester.drag(find.byType(ListView),
          const Offset(0, -AstrSpace.f144 * AstrSpace.f13));
      await tester.pumpAndSettle();
      expect(find.text('Row 20').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text('Footer actions')), before);
      expect(find.text('Footer actions').hitTestable(), findsOneWidget);
    });
    testWidgets('a footer stays fixed under a scrolling content-fit sheet',
        (WidgetTester tester) async {
      await open(tester,
          expand: false,
          many: true,
          footer: const SizedBox(height: AstrSize.control, child: Text('Footer actions')));
      expect(tester.getSize(find.byType(AstrSheet)).height,
          closeTo(600 * tall, 0.01));
      final Offset before = tester.getTopLeft(find.text('Footer actions'));
      await tester.drag(find.byType(SingleChildScrollView),
          const Offset(0, -AstrSpace.f144 * AstrSpace.f13));
      await tester.pumpAndSettle();
      expect(find.text('Row 20').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text('Footer actions')), before);
    });
    testWidgets('without a footer the sheet output is unchanged apart from height',
        (WidgetTester tester) async {
      await open(tester, many: true);
      expect(find.text('Footer actions'), findsNothing);
      expect(find.byType(ListView), findsOneWidget);
      final EdgeInsets padding =
          tester.widget<ListView>(find.byType(ListView)).padding! as EdgeInsets;
      expect(padding.bottom, AstrSpace.f34);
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
  group('modal motion', () {
    // The sheet and the dialog open and close over step f55; a dialog also
    // takes the arriving and leaving orbit curves (M-012, A-10).
    final List<Route<dynamic>> routes = <Route<dynamic>>[];

    Future<BuildContext> boot(WidgetTester tester, {bool still = false}) async {
      routes.clear();
      late BuildContext c;
      await tester.pumpWidget(MaterialApp(
          theme: AstrTheme.dark,
          navigatorObservers: <NavigatorObserver>[_RouteLog(routes)],
          home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Builder(builder: (BuildContext context) {
                c = context;
                return const Scaffold(body: SizedBox.shrink());
              }))));
      return c;
    }

    for (final bool still in <bool>[false, true]) {
      testWidgets(
          still
              ? 'reduced motion shows the sheet and the dialog at once'
              : 'the sheet opens and closes over f55',
          (WidgetTester tester) async {
        final BuildContext c = await boot(tester, still: still);
        unawaited(showAstrSheet<void>(
            context: c,
            builder: (BuildContext context) => const AstrSheet(
                title: 'Atmospherics',
                closeIcon: Icons.close,
                children: <Widget>[Text('Row')])));
        await tester.pumpAndSettle();
        final ModalBottomSheetRoute<dynamic> sheet =
            routes.last as ModalBottomSheetRoute<dynamic>;
        final Duration step = still ? Duration.zero : AstrTime.f55;
        expect(sheet.transitionDuration, step);
        expect(sheet.reverseTransitionDuration, step);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets(
          still
              ? 'reduced motion shows the dialog at once'
              : 'the dialog opens over f55 on orbit out and closes on orbit in',
          (WidgetTester tester) async {
        final BuildContext c = await boot(tester, still: still);
        unawaited(showAstrDialogResult(
            context: c, title: 'Delete', confirmLabel: 'Delete'));
        await tester.pump();
        await tester.pump(AstrTime.f55);
        final DialogRoute<dynamic> dialog = routes.last as DialogRoute<dynamic>;
        expect(dialog.transitionDuration, still ? Duration.zero : AstrTime.f55);
        if (!still) {
          final Iterable<CurvedAnimation> curved = tester
              .widgetList<FadeTransition>(find.ancestor(
                  of: find.byType(AstrDialog),
                  matching: find.byType(FadeTransition)))
              .map((FadeTransition t) => t.opacity)
              .whereType<CurvedAnimation>();
          expect(curved.map((CurvedAnimation a) => a.curve),
              contains(AstrCurves.orbitOut));
          expect(curved.map((CurvedAnimation a) => a.reverseCurve),
              contains(AstrCurves.orbitIn));
        }
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });
  group('AstrDialog', () {
    for (final String action in <String>['Understood', 'Ignore', 'Barrier', 'Escape', 'Back']) {
      testWidgets('detailed result distinguishes $action and restores focus',
          (WidgetTester tester) async {
        final FocusNode trigger = FocusNode();
        late BuildContext context;
        await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
          context = c;
          return Focus(focusNode: trigger, child: const Text('Recovery trigger'));
        })));
        trigger.requestFocus();
        await tester.pump();
        final Future<AstrDialogResult> result = showAstrDialogResult(
            context: context, title: 'Location services are off',
            message: 'Turn on location services in your device settings.',
            confirmLabel: 'Understood', cancelLabel: 'Ignore');
        await tester.pumpAndSettle();
        expect(trigger.hasPrimaryFocus, isFalse);
        if (action == 'Barrier') {
          await tester.tapAt(const Offset(AstrSpace.f5, AstrSpace.f5));
        } else if (action == 'Escape') {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else if (action == 'Back') {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.text(action));
        }
        await tester.pumpAndSettle();
        expect(await result, action == 'Understood' ? AstrDialogResult.primary
            : action == 'Ignore' ? AstrDialogResult.secondary : AstrDialogResult.dismissed);
        expect(trigger.hasPrimaryFocus, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        trigger.dispose();
      });
    }
    testWidgets('a concurrent request waits and receives only its own result',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox.shrink();
      })));
      final Future<AstrDialogResult> delete = showAstrDialogResult(
          context: context, title: 'Delete this place?', confirmLabel: 'Delete', cancelLabel: 'Keep place');
      final Future<AstrDialogResult> gps = showAstrDialogResult(context: context,
          title: 'Location services are off', confirmLabel: 'Understood', cancelLabel: 'Ignore');
      await tester.pumpAndSettle();
      expect(find.byType(AstrDialog), findsOneWidget);
      expect(find.text('Location services are off'), findsNothing);
      await tester.tap(find.text('Keep place'));
      await tester.pumpAndSettle();
      expect(await delete, AstrDialogResult.secondary);
      expect(find.byType(AstrDialog), findsOneWidget);
      expect(find.text('Location services are off'), findsOneWidget);
      await tester.tapAt(const Offset(AstrSpace.f5, AstrSpace.f5));
      await tester.pumpAndSettle();
      expect(await gps, AstrDialogResult.dismissed);
      expect(find.byType(AstrDialog), findsNothing);
    });
    testWidgets('a waiting request whose caller unmounts resolves dismissed unopened',
        (WidgetTester tester) async {
      late BuildContext root;
      late BuildContext waiting;
      bool show = true;
      late StateSetter toggle;
      await tester.pumpWidget(host(StatefulBuilder(builder: (BuildContext c, StateSetter set) {
        root = c;
        toggle = set;
        return show ? Builder(builder: (BuildContext w) {
          waiting = w;
          return const SizedBox.shrink();
        }) : const SizedBox.shrink();
      })));
      final Future<AstrDialogResult> first = showAstrDialogResult(
          context: root, title: 'Delete this place?', confirmLabel: 'Delete');
      final Future<AstrDialogResult> second = showAstrDialogResult(context: waiting,
          title: 'Location services are off', confirmLabel: 'Understood', cancelLabel: 'Ignore');
      await tester.pumpAndSettle();
      toggle(() => show = false);
      await tester.pump();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await first, AstrDialogResult.primary);
      expect(await second, AstrDialogResult.dismissed);
      expect(find.byType(AstrDialog), findsNothing);
    });
    testWidgets('the title names the modal route for assistive technology',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      late BuildContext context;
      await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox.shrink();
      })));
      unawaited(showAstrDialogResult(context: context, title: 'Location services are off',
          message: 'Turn on location services in your device settings.',
          confirmLabel: 'Understood', cancelLabel: 'Ignore'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.text('Location services are off')),
          matchesSemantics(label: 'Location services are off', isHeader: true, namesRoute: true));
      handle.dispose();
    });
    testWidgets('short viewport and 200 percent text scroll full stacked actions',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(theme: AstrTheme.dark,
          builder: (BuildContext c, Widget? child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2), disableAnimations: true),
              child: child!),
          home: Builder(builder: (BuildContext c) {
            context = c;
            return const Scaffold();
          })));
      final Future<AstrDialogResult> result = showAstrDialogResult(context: context,
          title: 'Location services are off',
          message: 'Turn on location services in your device settings to use your current location. You can also choose a place manually.',
          confirmLabel: 'Understood', cancelLabel: 'Ignore');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AstrDialog)).height, lessThanOrEqualTo(400 - AstrSpace.f21 * 2));
      expect(tester.getTopLeft(find.text('Ignore')).dy,
          lessThan(tester.getTopLeft(find.text('Understood')).dy));
      await tester.ensureVisible(find.text('Understood'));
      await tester.pumpAndSettle();
      final Finder button = find.widgetWithText(AstrGlassButton, 'Understood');
      expect(tester.getSize(button).height, greaterThanOrEqualTo(AstrSize.control));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(await result, AstrDialogResult.primary);
    });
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
    testWidgets('stackActions stacks the actions at every width, secondary above primary, f8 apart',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox.shrink();
      })));
      final Future<AstrDialogResult> result = showAstrDialogResult(
          context: context,
          title: 'Couldn’t find your location',
          message: 'Choose a place manually or try again.',
          confirmLabel: 'Choose location',
          cancelLabel: 'Try again',
          stackActions: true);
      await tester.pumpAndSettle();
      final Finder secondary = find.widgetWithText(AstrGlassButton, 'Try again');
      final Finder primary = find.widgetWithText(AstrGlassButton, 'Choose location');
      expect(tester.getTopLeft(secondary).dy, lessThan(tester.getTopLeft(primary).dy));
      expect(tester.getBottomLeft(secondary).dy + AstrSpace.f8, tester.getTopLeft(primary).dy);
      expect(tester.getSize(secondary).width, tester.getSize(primary).width);
      expect(tester.getSize(secondary).width,
          tester.getSize(find.byType(AstrDialog)).width - AstrSpace.f21 * 2);
      await tester.tap(secondary);
      await tester.pumpAndSettle();
      expect(await result, AstrDialogResult.secondary);
    });
    testWidgets('without stackActions short labels still share a row',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox.shrink();
      })));
      unawaited(showAstrDialogResult(
          context: context, title: 'Delete this place?', confirmLabel: 'Delete', cancelLabel: 'Keep'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.widgetWithText(AstrGlassButton, 'Keep')).dy,
          tester.getTopLeft(find.widgetWithText(AstrGlassButton, 'Delete')).dy);
    });
    group('a required decision (dismissible false)', () {
      for (final String action in <String>['Barrier', 'Escape', 'Back']) {
        testWidgets('$action leaves the dialog open and completes nothing',
            (WidgetTester tester) async {
          late BuildContext context;
          await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
            context = c;
            return const SizedBox.shrink();
          })));
          bool completed = false;
          final Future<AstrDialogResult> result = showAstrDialogResult(
              context: context,
              title: 'Couldn’t find your location',
              message: 'Choose a place manually or try again.',
              confirmLabel: 'Choose location',
              cancelLabel: 'Try again',
              stackActions: true,
              dismissible: false);
          unawaited(result.then((_) => completed = true));
          await tester.pumpAndSettle();
          if (action == 'Barrier') {
            await tester.tapAt(const Offset(AstrSpace.f5, AstrSpace.f5));
          } else if (action == 'Escape') {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          } else {
            await tester.binding.handlePopRoute();
          }
          await tester.pumpAndSettle();
          expect(find.byType(AstrDialog), findsOneWidget);
          expect(completed, isFalse);
          await tester.tap(find.text('Choose location'));
          await tester.pumpAndSettle();
          expect(await result, AstrDialogResult.primary);
          expect(find.byType(AstrDialog), findsNothing);
        });
      }
      testWidgets('either action still returns its result',
          (WidgetTester tester) async {
        late BuildContext context;
        await tester.pumpWidget(host(Builder(builder: (BuildContext c) {
          context = c;
          return const SizedBox.shrink();
        })));
        final Future<AstrDialogResult> result = showAstrDialogResult(
            context: context,
            title: 'Couldn’t find your location',
            confirmLabel: 'Choose location',
            cancelLabel: 'Try again',
            dismissible: false);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(await result, AstrDialogResult.secondary);
      });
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
    testWidgets('a busy Retry is disabled, announces progress and cannot submit twice',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int presses = 0;
      await tester.pumpWidget(host(AstrStatus(
          kind: AstrStatusKind.unavailable,
          title: 'Weather unavailable for this time',
          actionLabel: 'Retry',
          actionBusy: true,
          onAction: () => presses++)));
      expect(tester.widget<AstrGlassButton>(find.byType(AstrGlassButton)).onPressed, isNull);
      await tester.tap(find.text('Retry'), warnIfMissed: false);
      await tester.tapAt(tester.getTopLeft(find.widgetWithText(AstrHitTarget, 'Retry')) + const Offset(AstrSpace.f3, AstrSpace.f3));
      expect(presses, 0);
      expect(find.bySemanticsLabel(RegExp('Retry')), findsOneWidget);
      expect(tester.getSemantics(find.text('Retry')).value, 'In progress');
      // The title stays: a busy Retry does not replace the explanation.
      expect(find.text('Weather unavailable for this time'), findsOneWidget);
      semantics.dispose();
    });
    testWidgets('a long explanation wraps inside the measure at 200% text and keeps Retry',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(theme: AstrTheme.dark,
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
          home: const Scaffold(body: SingleChildScrollView(child: AstrStatus(
              kind: AstrStatusKind.unavailable,
              title: 'Observing guidance is unavailable without weather data.',
              detail: 'Light-pollution information is unavailable for this place.',
              actionLabel: 'Retry',
              actionBusy: true,
              onAction: _noop)))));
      expect(tester.takeException(), isNull);
      expect(find.text('Light-pollution information is unavailable for this place.'), findsOneWidget);
      expect(tester.getSize(find.byType(AstrStatus)).width, lessThanOrEqualTo(390));
      expect(find.text('Retry'), findsOneWidget);
    });
  });
  group('AstrToast', () {
    testWidgets('an empty message shows no toast shell',
        (WidgetTester tester) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, '   ');
      await tester.pumpAndSettle();
      expect(find.byType(AstrToast), findsNothing);
      await tester.pumpWidget(host(const AstrToast(message: '')));
      expect(find.byType(BackdropFilter), findsNothing);
    });
    testWidgets('long factual text wraps completely inside the measure at 200% text',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const String message = 'This saved place could not be updated because the device storage is full. Free some space and try again.';
      late BuildContext c;
      await tester.pumpWidget(MaterialApp(theme: AstrTheme.dark,
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2), disableAnimations: true),
              child: child!),
          home: Scaffold(body: Builder(builder: (BuildContext context) {
            c = context;
            return const SizedBox.shrink();
          }))));
      showAstrToast(c, message, kind: AstrToastKind.error);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.renderObject<RenderParagraph>(find.text(message)).didExceedMaxLines, isFalse);
      final Rect toast = tester.getRect(find.byType(AstrToast));
      expect(toast.width, lessThanOrEqualTo(AstrLayout.w377));
      expect(toast.left, greaterThanOrEqualTo(AstrSpace.f21));
      expect(toast.right, lessThanOrEqualTo(390 - AstrSpace.f21));
      expect(toast.bottom, closeTo(844 - AstrNavBar.height - AstrSpace.f34, 0.01));
    });
    testWidgets('assistive technology can dismiss the announced toast',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'Place saved');
      await tester.pumpAndSettle();
      final SemanticsNode node = tester.getSemantics(find.byType(AstrToast));
      expect(node, containsSemantics(isLiveRegion: true, label: 'Place saved', hasTapAction: true));
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      expect(find.byType(AstrToast), findsNothing);
      handle.dispose();
    });
    testWidgets('root-overlay toast text has no fallback underline outside a Material',
        (WidgetTester tester) async {
      late BuildContext c;
      await tester.pumpWidget(MaterialApp(theme: AstrTheme.dark,
          home: Builder(builder: (BuildContext context) {
            c = context;
            return const SizedBox.shrink();
          })));
      showAstrToast(c, 'Place saved');
      await tester.pumpAndSettle();
      final TextStyle? style = tester.renderObject<RenderParagraph>(find.text('Place saved')).text.style;
      expect(style?.decoration, isNot(TextDecoration.underline));
    });
    testWidgets('many messages replace one toast and leave no stale overlay',
        (WidgetTester tester) async {
      late BuildContext c;
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'First');
      showAstrToast(c, 'Second');
      showAstrToast(c, 'Third', kind: AstrToastKind.error);
      await tester.pumpAndSettle();
      expect(find.byType(AstrToast), findsOneWidget);
      expect(find.text('Third'), findsOneWidget);
      await tester.tap(find.text('Third'));
      await tester.pump();
      expect(find.byType(AstrToast), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
      // An overlay torn down before its toast ever built leaves nothing to remove twice.
      showAstrToast(c, 'Torn down');
      await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
        c = context;
        return const SizedBox.shrink();
      })));
      showAstrToast(c, 'Fresh');
      await tester.pumpAndSettle();
      expect(find.text('Fresh'), findsOneWidget);
      expect(find.text('Torn down'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(AstrToast), findsNothing);
      expect(tester.takeException(), isNull);
    });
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
    group('entrance timing', () {
      // The entrance is step f21 on the arriving orbit curve (M-011, A-09).
      Future<BuildContext> open(WidgetTester tester, {bool still = false}) async {
        late BuildContext c;
        await tester.pumpWidget(host(Builder(builder: (BuildContext context) {
          c = context;
          return const SizedBox.shrink();
        }), still: still));
        return c;
      }

      FadeTransition fadeOf(WidgetTester tester) => tester.widget<FadeTransition>(
          find
              .ancestor(
                  of: find.byType(AstrToast),
                  matching: find.byType(FadeTransition))
              .first);

      testWidgets('fades and slides in over f21 on the orbit-out curve',
          (WidgetTester tester) async {
        final BuildContext c = await open(tester);
        showAstrToast(c, 'Saved');
        await tester.pump();
        final Animation<double> opacity = fadeOf(tester).opacity;
        expect(opacity, isA<CurvedAnimation>());
        final CurvedAnimation curved = opacity as CurvedAnimation;
        expect(curved.curve, AstrCurves.orbitOut);
        expect((curved.parent as AnimationController).duration, AstrTime.f21);
        expect(opacity.value, 0);
        await tester.pump(AstrTime.f21 ~/ 2);
        expect(opacity.value, closeTo(AstrCurves.orbitOut.transform(0.5), 0.01));
        expect(opacity.value, inExclusiveRange(0, 1));
        await tester.pump(AstrTime.f21 ~/ 2);
        expect(opacity.value, 1);
        final SlideTransition slide = tester.widget<SlideTransition>(find
            .ancestor(
                of: find.byType(AstrToast),
                matching: find.byType(SlideTransition))
            .first);
        expect(slide.position.value, Offset.zero);
        await tester.pump(const Duration(seconds: 6));
        expect(find.byType(AstrToast), findsNothing);
      });

      testWidgets('reduced motion shows the toast at once, with no fade',
          (WidgetTester tester) async {
        final BuildContext c = await open(tester, still: true);
        showAstrToast(c, 'Saved');
        await tester.pump();
        expect(
            find.ancestor(
                of: find.byType(AstrToast),
                matching: find.byType(FadeTransition)),
            findsNothing);
        expect(find.byType(SlideTransition), findsNothing);
        expect(find.byType(AstrToast), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        expect(find.byType(AstrToast), findsNothing);
      });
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

void _noop() {}

/// Records the routes a navigator pushes, so a test can read their timing.
class _RouteLog extends NavigatorObserver {
  _RouteLog(this.routes);
  final List<Route<dynamic>> routes;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);
}
