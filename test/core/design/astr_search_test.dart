// Search group and scope line (website/content/components/search-group.mdx and
// scope-line.mdx). A group is a labelled region: the heading, at most one quiet
// info pill directly under it, and the rows, 8 apart in one column. The Retry is
// the small replay icon beside the pill, once, never inside it, with a 55 hit
// area, and is gone while it runs. A settled status is heard once; nothing here
// is a miss unless the status says so. Narrow width and 200 percent text wrap
// and never scroll sideways.
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_search.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

Widget _host(Widget child,
        {double width = AstrLayout.w377, double scale = 1}) =>
    MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, child: SingleChildScrollView(child: child)),
        ),
      ),
    );

List<Widget> _rows([int count = 2]) => <Widget>[
      for (int i = 0; i < count; i++)
        AstrListRow(
            key: ValueKey<int>(i),
            title: 'Row $i',
            subtitle: 'Designation $i · Comet',
            trailingIcon: TablerIcons.chevronRight,
            onPressed: () {}),
    ];

Widget _group({
  List<Widget>? rows,
  AstrSearchGroupStatus status = AstrSearchGroupStatus.none,
  String? text,
  String? spoken,
  VoidCallback? onRetry,
  bool busy = false,
}) =>
    AstrSearchGroup(
      label: 'Small bodies',
      rows: rows ?? _rows(),
      status: status,
      statusText: text,
      spokenStatus: spoken,
      onRetry: onRetry,
      retryLabel: 'Retry JPL',
      retryBusy: busy,
      busyText: 'Searching JPL',
    );

final Finder _pill = find.byType(AstrPill);
final Finder _retry = find.byType(AstrBusyAction);

void main() {
  group('search group', () {
    testWidgets('Heading plus the one status pill; no empty card',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          rows: <Widget>[],
          status: AstrSearchGroupStatus.confirmedMiss,
          text: 'No match in Popular objects')));
      expect(find.byType(AstrSectionHeader), findsOneWidget);
      expect(find.text('Small bodies'), findsOneWidget);
      expect(_pill, findsOneWidget);
      expect(find.text('No match in Popular objects'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing);
      expect(find.byType(AstrGlassCard), findsNothing);
      expect(_retry, findsNothing);
    });

    testWidgets('a group with no rows and no status draws nothing',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(rows: <Widget>[])));
      expect(find.byType(AstrSectionHeader), findsNothing);
      expect(_pill, findsNothing);
    });

    testWidgets('rows alone: no pill, no Retry, rows 8 apart in one column',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(rows: _rows(3))));
      expect(_pill, findsNothing);
      expect(_retry, findsNothing);
      final List<Rect> boxes = <Rect>[
        for (int i = 0; i < 3; i++)
          tester.getRect(find.byKey(ValueKey<int>(i))),
      ];
      expect(boxes[1].top - boxes[0].bottom, AstrSpace.f8);
      expect(boxes[2].top - boxes[1].bottom, AstrSpace.f8);
      expect(boxes[0].left, boxes[1].left);
      expect(boxes[0].width, boxes[1].width);
      final Rect heading = tester.getRect(find.byType(AstrSectionHeader));
      expect(boxes[0].top - heading.bottom, AstrSpace.f8);
    });

    testWidgets('the pill is quiet, info and sits under the heading above the rows',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.rateLimited,
          text: 'JPL is busy · Try again shortly')));
      final AstrPill pill = tester.widget<AstrPill>(_pill);
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);
      final Rect heading = tester.getRect(find.byType(AstrSectionHeader));
      final Rect pillBox = tester.getRect(_pill);
      final Rect firstRow = tester.getRect(find.byKey(const ValueKey<int>(0)));
      expect(pillBox.top - heading.bottom, AstrSpace.f8);
      expect(firstRow.top - pillBox.bottom, AstrSpace.f8);
    });

    testWidgets(
        '`Partial results · {reason}` and `Showing the first 50 · Refine your search` pills; rows kept',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.partial,
          text: 'Partial results · JPL did not answer',
          spoken: 'Some sources did not answer')));
      expect(find.text('Partial results · JPL did not answer'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNWidgets(2));
      await tester.pumpWidget(_host(_group(
          rows: _rows(3), status: AstrSearchGroupStatus.truncated)));
      expect(find.text('Showing the first 50 · Refine your search'),
          findsOneWidget);
      expect(find.byType(AstrListRow), findsNWidgets(3));
      expect(find.textContaining(RegExp(r'\b\d+ results?\b')), findsNothing,
          reason: 'a truncated group says it was limited, never a count');
    });

    testWidgets('only the two statuses that name no service have words of their own',
        (WidgetTester tester) async {
      await tester.pumpWidget(
          _host(_group(status: AstrSearchGroupStatus.offline)));
      expect(find.text('Offline'), findsOneWidget);
      expect(
          () => AstrSearchGroup(
              label: 'x',
              rows: const <Widget>[],
              status: AstrSearchGroupStatus.timedOut),
          throwsAssertionError);
      expect(AstrSearchGroupStatus.timedOut.words, isNull);
      expect(AstrSearchGroupStatus.truncated.spokenWords,
          'Results were limited to 50. Refine your search');
    });

    for (final (AstrSearchGroupStatus, bool) c in <(AstrSearchGroupStatus, bool)>[
      (AstrSearchGroupStatus.timedOut, true),
      (AstrSearchGroupStatus.unavailable, true),
      (AstrSearchGroupStatus.partial, true),
      (AstrSearchGroupStatus.searching, false),
      (AstrSearchGroupStatus.offline, false),
      (AstrSearchGroupStatus.rateLimited, false),
      (AstrSearchGroupStatus.unsupported, false),
      (AstrSearchGroupStatus.truncated, false),
      (AstrSearchGroupStatus.confirmedMiss, false),
      (AstrSearchGroupStatus.paused, false),
    ]) {
      testWidgets(
          'Retry is offered for ${c.$1.name}: ${c.$2}, once, never in the pill',
          (WidgetTester tester) async {
        int taps = 0;
        await tester.pumpWidget(_host(_group(
            status: c.$1, text: 'Words for ${c.$1.name}', onRetry: () => taps++)));
        expect(_pill, findsOneWidget);
        expect(_retry, c.$2 ? findsOneWidget : findsNothing);
        expect(find.descendant(of: _pill, matching: _retry), findsNothing);
        expect(find.descendant(of: _retry, matching: _pill), findsNothing);
        if (c.$2) {
          await tester.tap(_retry);
          expect(taps, 1);
        }
      });
    }

    testWidgets('a Retry the screen does not give is not drawn',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.unavailable,
          text: 'Satellite search not available')));
      expect(_retry, findsNothing);
      expect(_pill, findsOneWidget);
    });

    testWidgets('Retry is the replay icon with a 55 hit area and its own name',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.timedOut,
          text: 'JPL took too long',
          onRetry: () {})));
      final AstrBusyAction retry = tester.widget<AstrBusyAction>(_retry);
      expect(retry.icon, TablerIcons.rotate);
      expect(retry.label, 'Retry JPL');
      final Size hit = tester.getSize(
          find.descendant(of: _retry, matching: find.byType(AstrHitTarget)).first);
      expect(hit.width, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(hit.height, greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(find.text('Retry JPL'), findsNothing,
          reason: 'the Retry is an icon, never a labelled button');
    });

    testWidgets('while Retry runs the group shows searching and the Retry is gone',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.timedOut,
          text: 'JPL took too long',
          onRetry: () {},
          busy: true)));
      expect(_retry, findsNothing);
      expect(find.text('Searching JPL'), findsOneWidget);
      expect(find.text('JPL took too long'), findsNothing);
      expect(_pill, findsOneWidget);
      expect(find.byType(AstrListRow), findsNWidgets(2),
          reason: 'the rows are kept while the retry runs');
      // The answer replaces the status quietly: no toast, no leftover pill.
      await tester.pumpWidget(_host(_group()));
      expect(_pill, findsNothing);
      expect(_retry, findsNothing);
    });

    testWidgets('a busy flag on a status that cannot retry changes nothing',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_group(
          status: AstrSearchGroupStatus.rateLimited,
          text: 'JPL is busy · Try again shortly',
          busy: true)));
      expect(find.text('JPL is busy · Try again shortly'), findsOneWidget);
      expect(find.text('Searching JPL'), findsNothing);
    });

    group('assistive technology', () {
      testWidgets('the group is a labelled region of its own',
          (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await tester.pumpWidget(_host(_group()));
        expect(
            tester.getSemantics(find.byType(AstrSearchGroup)),
            matchesSemantics(label: 'Small bodies'));
        handle.dispose();
      });

      testWidgets('a settled status is one live region with its spoken words',
          (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await tester.pumpWidget(_host(_group(
            status: AstrSearchGroupStatus.timedOut,
            text: 'JPL took too long',
            spoken: 'JPL took too long to answer. Retry',
            onRetry: () {})));
        final Finder live = find.byWidgetPredicate(
            (Widget w) => w is Semantics && (w.properties.liveRegion ?? false));
        expect(live, findsOneWidget);
        expect(tester.getSemantics(live).label,
            'JPL took too long to answer. Retry');
        expect(tester.getSemantics(live).label, isNot(contains('Retry JPL')),
            reason: 'the Retry is its own control, not part of the announcement');
        handle.dispose();
      });

      testWidgets('searching and no status are not announced',
          (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final Finder live = find.byWidgetPredicate(
            (Widget w) => w is Semantics && (w.properties.liveRegion ?? false));
        await tester.pumpWidget(_host(_group(
            status: AstrSearchGroupStatus.searching, text: 'Searching JPL')));
        expect(live, findsNothing);
        await tester.pumpWidget(_host(_group()));
        expect(live, findsNothing);
        await tester.pumpWidget(_host(_group(
            status: AstrSearchGroupStatus.timedOut,
            text: 'JPL took too long',
            onRetry: () {},
            busy: true)));
        expect(live, findsNothing, reason: 'a running retry is searching');
        handle.dispose();
      });

      testWidgets('truncated and offline carry their spoken defaults',
          (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await tester.pumpWidget(_host(
            _group(rows: _rows(1), status: AstrSearchGroupStatus.truncated)));
        expect(find.bySemanticsLabel('Results were limited to 50. Refine your search'),
            findsOneWidget);
        await tester.pumpWidget(
            _host(_group(status: AstrSearchGroupStatus.offline)));
        expect(find.bySemanticsLabel('Offline. Online results are not available'),
            findsOneWidget);
        handle.dispose();
      });
    });

    for (final double scale in <double>[1, 2]) {
      testWidgets(
          'Single column, wrap, Retry hit area 55, no horizontal scroll at width 233 and text ×$scale',
          (WidgetTester tester) async {
        const String long =
            'Partial results · JPL and the name index did not answer in time';
        await tester.pumpWidget(_host(
            AstrSearchGroup(
              label: 'Small bodies and the comet fragments that share a designation',
              rows: <Widget>[
                AstrListRow(
                    key: const ValueKey<int>(0),
                    title: 'Comet C/2025 R3-B (PANSTARRS) fragment',
                    subtitle:
                        'C/2025 R3-B · Comet fragment · Also known as PANSTARRS B, C/2025 R3 B',
                    trailingIcon: TablerIcons.chevronRight,
                    onPressed: () {}),
                AstrListRow(
                    key: const ValueKey<int>(1),
                    title: 'Ceres',
                    subtitle: '1 Ceres · Dwarf planet',
                    trailingIcon: TablerIcons.chevronRight,
                    onPressed: () {}),
              ],
              status: AstrSearchGroupStatus.partial,
              statusText: long,
              onRetry: () {},
              retryLabel: 'Retry JPL',
            ),
            width: AstrLayout.w233,
            scale: scale));
        expect(tester.takeException(), isNull);
        expect(
            find.descendant(
                of: find.byType(AstrSearchGroup),
                matching: find.byType(Scrollable)),
            findsNothing);
        final Rect group = tester.getRect(find.byType(AstrSearchGroup));
        expect(group.width, AstrLayout.w233);
        for (final Finder part in <Finder>[
          find.byKey(const ValueKey<int>(0)),
          find.byKey(const ValueKey<int>(1)),
          _pill,
          _retry,
        ]) {
          final Rect box = tester.getRect(part);
          expect(box.left, greaterThanOrEqualTo(group.left));
          expect(box.right, lessThanOrEqualTo(group.right));
        }
        final Rect row0 = tester.getRect(find.byKey(const ValueKey<int>(0)));
        final Rect row1 = tester.getRect(find.byKey(const ValueKey<int>(1)));
        expect(row0.left, row1.left, reason: 'one column');
        expect(row1.top, greaterThanOrEqualTo(row0.bottom));
        // The pill words are in full, wrapped rather than cut.
        expect(find.text(long), findsOneWidget);
        final Size hit = tester.getSize(
            find.descendant(of: _retry, matching: find.byType(AstrHitTarget)).first);
        expect(hit.shortestSide, greaterThanOrEqualTo(AstrSize.touchTarget));
        if (scale > 1) {
          expect(tester.getSize(_pill).height,
              greaterThan(AstrText.micro.fontSize! * 2),
              reason: 'the pill grows in height instead of clipping');
        }
      });
    }
  });

  group('scope line', () {
    testWidgets('names what was searched in the muted label step',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const AstrScopeLine('Searched Popular objects and live JPL')));
      expect(find.text('Searched Popular objects and live JPL'),
          findsOneWidget);
      final Text text = tester.widget<Text>(
          find.text('Searched Popular objects and live JPL'));
      expect(text.style!.color, AstrRoles.muted);
      expect(text.style!.fontSize, AstrText.labelMd.fontSize);
      expect(_pill, findsNothing);
    });

    testWidgets('an empty query draws nothing', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrScopeLine('  ', note: 'Offline')));
      expect(find.byType(Text), findsNothing);
      expect(_pill, findsNothing);
    });

    testWidgets('a partial, offline or truncated search adds the one quiet info pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrScopeLine(
          'Popular objects only',
          note: 'Offline · Showing saved results')));
      final AstrPill pill = tester.widget<AstrPill>(_pill);
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);
      expect(find.text('Offline · Showing saved results'), findsOneWidget);
      expect(_retry, findsNothing, reason: 'the scope line offers no Retry');
      final Rect line = tester.getRect(find.text('Popular objects only'));
      expect(tester.getRect(_pill).top - line.bottom, greaterThanOrEqualTo(AstrSpace.f8));
    });

    testWidgets('it is one reading and never a live region',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrScopeLine(
          'Searched Popular objects and name index',
          note: 'Partial results · Some sources did not answer',
          spokenNote: 'Some sources did not answer')));
      expect(
          find.byWidgetPredicate(
              (Widget w) => w is Semantics && (w.properties.liveRegion ?? false)),
          findsNothing);
      expect(
          tester.getSemantics(find.byType(AstrScopeLine)).label,
          contains('Searched Popular objects and name index'));
      expect(tester.getSemantics(find.byType(AstrScopeLine)).label,
          contains('Some sources did not answer'));
      handle.dispose();
    });

    for (final double scale in <double>[1, 2]) {
      testWidgets('wraps at width 233 and text ×$scale with no horizontal scroll',
          (WidgetTester tester) async {
        const String words =
            'Searched Popular objects, active satellites, the name index and live JPL';
        await tester.pumpWidget(_host(
            const AstrScopeLine(words,
                note: 'Showing the first 50 · Refine your search'),
            width: AstrLayout.w233,
            scale: scale));
        expect(tester.takeException(), isNull);
        expect(find.byType(Scrollable).evaluate().length, 1,
            reason: 'only the test host scrolls');
        final Rect line = tester.getRect(find.byType(AstrScopeLine));
        expect(line.width, AstrLayout.w233);
        final Rect text = tester.getRect(find.text(words));
        expect(text.right, lessThanOrEqualTo(line.right));
        expect(tester.getSize(find.text(words)).height,
            greaterThan(AstrText.labelMd.fontSize! * 1.5),
            reason: 'the scope words wrap in full');
        final Rect pill = tester.getRect(_pill);
        expect(pill.right, lessThanOrEqualTo(line.right));
      });
    }
  });
}
