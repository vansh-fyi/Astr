// List rows, choice groups and readouts (website/AGENTS.md, Components,
// "States", and prime rule 7). A row is plain glass at least 55 tall with the
// `.app-hour` cell states: pressed squeezes to 0.97 and glows, hover lifts and
// glows, focus shows a ring, disabled is Mag.m2, and no glow at rest. A
// selected row is drawn with the tone edge and wash and reports itself as
// selected through Semantics, pressable or static; it adds words only when
// `selectedLabel` is given. The current hour of the hourly list keeps an accent
// wash and no word. A choice group marks one compact glass button selected. Readouts mirror
// `.app-readout`; the grid fits as many 144-minimum columns as the width allows.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

Widget _host(Widget child,
        {bool still = false, double width = AstrLayout.w377}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: Center(child: SizedBox(width: width, child: child)),
          ),
        ),
      ),
    );

/// The same host as [_host], at the given text scale.
Widget _scaledHost(Widget child, double scale) => MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Center(child: SizedBox(width: AstrLayout.w377, child: child)),
      ),
    );

final Finder _row = find.byType(AstrListRow);

Finder _inside<T>(Finder of) =>
    find.descendant(of: of, matching: find.byType(T));

BoxDecoration _decoration(WidgetTester tester) => tester
    .widget<AnimatedContainer>(_inside<AnimatedContainer>(_row).first)
    .decoration! as BoxDecoration;

Rect _box(WidgetTester tester) =>
    tester.getRect(_inside<AnimatedContainer>(_row).first);

double _scale(WidgetTester tester) =>
    tester.widget<AnimatedScale>(_inside<AnimatedScale>(_row)).scale;

Iterable<double> _opacities(WidgetTester tester, Finder of) => tester
    .widgetList<Opacity>(
        find.descendant(of: of, matching: find.byType(Opacity)))
    .map((Opacity o) => o.opacity);

void main() {
  testWidgets('a short row sits on the centre of its least height (UAT 19, test 11)', (WidgetTester tester) async {
    await tester.pumpWidget(_host(const AstrListRow(title: 'Red mode')));
    expect(tester.getSize(_row).height, greaterThanOrEqualTo(AstrSpace.f55));
    expect(tester.getCenter(find.text('Red mode')).dy, closeTo(tester.getCenter(_row).dy, 0.5));
  });

  group('AstrHourlyList', () {
    const List<AstrHour> hours = <AstrHour>[
      AstrHour(
          time: '21:00',
          cloud: '12%',
          temperature: '9°',
          wind: '11 km/h',
          seeing: 'Good',
          now: true),
      AstrHour(
          time: '22:00',
          cloud: '21%',
          temperature: '8°',
          wind: '13 km/h',
          seeing: 'Fair'),
    ];
    testWidgets('shows six columns and all values, and the current hour has a wash and no word',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrHourlyList(hours: hours)));
      for (final String text in <String>[
        'HOURLY FORECAST',
        'TIME',
        'CLOUD',
        'TEMP',
        'WIND',
        'JET STREAM',
        'SEEING',
        '21:00',
        '12%',
        '9°',
        '11 km/h',
        'Good',
        '22:00'
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.text('Now'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      final List<TableRow> rows = tester.widget<Table>(find.byType(Table)).children;
      final BoxDecoration now = rows[1].decoration! as BoxDecoration;
      final BoxDecoration later = rows[2].decoration! as BoxDecoration;
      expect(now.color, AstrRoles.accent.withValues(alpha: Mag.m4));
      expect(later.color, isNull);
      expect((now.border! as Border).top.color, AstrRoles.hair);
      expect((now.border! as Border).top.width, AstrSize.hairline);
      expect(tester.widget<Text>(find.text('12%')).style!.fontFeatures,
          const <FontFeature>[FontFeature.tabularFigures()]);
    });
    testWidgets(
        'cloud and seeing tints colour only those two values; null keeps the text colour',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrHourlyList(hours: <AstrHour>[
        AstrHour(
            time: '21:00',
            cloud: '12%',
            temperature: '9°',
            wind: '11 km/h',
            seeing: 'Good',
            cloudColor: AstrTone.auroraGreen.color,
            seeingColor: AstrTone.oxygenAirglow.color),
        const AstrHour(
            time: '22:00',
            cloud: '21%',
            temperature: '8°',
            wind: '13 km/h',
            seeing: 'Fair'),
      ])));
      Color? colour(String text) =>
          tester.widget<Text>(find.text(text)).style!.color;
      expect(colour('12%'), AstrTone.auroraGreen.color);
      expect(colour('Good'), AstrTone.oxygenAirglow.color);
      for (final String text in <String>['21:00', '9°', '11 km/h']) {
        expect(colour(text), AstrText.labelMd.color);
      }
      // No tint given: every value of the second row keeps the text colour.
      for (final String text in <String>['22:00', '21%', '8°', '13 km/h', 'Fair']) {
        expect(colour(text), AstrText.labelMd.color);
      }
      // The value text stays beside the tint.
      expect(find.text('12%'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
    });
    testWidgets('empty list names the normal empty state and custom note',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrHourlyList(hours: <AstrHour>[])));
      expect(find.text('No hourly forecast for this night'), findsOneWidget);
      await tester.pumpWidget(_host(
          const AstrHourlyList(hours: <AstrHour>[], note: 'No night here')));
      expect(find.text('No night here'), findsOneWidget);
    });
    testWidgets('the longest words are never cut, at 320 and at larger text', (WidgetTester tester) async {
      const AstrHourlyList longest = AstrHourlyList(hours: <AstrHour>[
        AstrHour(
            time: '21:00',
            cloud: '100%',
            temperature: '-10°',
            wind: '113 km/h',
            jetStream: '292 km/h',
            seeing: 'Extremely Poor'),
      ]);
      for (final (double width, double scale) in <(double, double)>[(377, 1), (320, 1), (377, 2)]) {
        await tester.pumpWidget(_scaledHost(SizedBox(width: width, child: longest), scale));
        await tester.drag(find.byType(Table), const Offset(-2000, 0));
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final String text in <String>['100%', '292 km/h', 'JET STREAM', 'Extremely Poor']) {
          expect(tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines, isFalse);
        }
        expect(tester.getRect(find.text('Extremely Poor')).right,
            lessThanOrEqualTo(tester.getRect(find.byType(AstrHourlyList)).right),
            reason: 'the last column can always be reached');
      }
    });
    testWidgets('an unknown jet stream reads --', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrHourlyList(hours: hours)));
      expect(find.text('--'), findsNWidgets(2));
    });
  });
  group('AstrListRow', () {
    testWidgets('wraps a trailing pill and the Selected pill at 200% text',
        (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
              size: Size(390, 844), textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SizedBox(
              width: 390,
              child: AstrListRow(
                title: 'Paris',
                selected: true,
                selectedLabel: 'Selected',
                trailing: const AstrPill('Stale', quiet: true),
                onPressed: () {},
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('Selected'), findsOneWidget);
      expect(find.text('Stale'), findsOneWidget);
    });
    testWidgets('is at least 55 tall, plain glass at rest, and calls onPressed',
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrListRow(
          title: 'Paris',
          subtitle: '48.85, 2.35',
          onPressed: () => presses++)));

      expect(tester.getSize(_row).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(tester.widget<Text>(find.text('Paris')).style, AstrText.heading);
      expect(tester.widget<Text>(find.text('Paris')).maxLines, 1);
      expect(tester.widget<Text>(find.text('48.85, 2.35')).style,
          AstrText.labelSm);
      expect(tester.widget<Text>(find.text('48.85, 2.35')).maxLines, 2);

      final BoxDecoration rest = _decoration(tester);
      expect(rest.boxShadow, isNull);
      expect(rest.borderRadius, BorderRadius.circular(AstrRadius.f13));
      expect((rest.border! as Border).top.color, AstrRoles.hair);

      await tester.tap(_row);
      expect(presses, 1);
    });

    for (final bool still in <bool>[false, true]) {
      testWidgets(
          'squeezes${still ? ' only with motion' : ''} and glows in its tone while held',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(
            AstrListRow(
                title: 'Paris', tone: AstrTone.auroraGreen, onPressed: () {}),
            still: still));
        expect(_scale(tester), 1);

        final TestGesture gesture =
            await tester.startGesture(tester.getCenter(_row));
        await tester.pump(kPressTimeout);
        await tester.pumpAndSettle();
        expect(_scale(tester), still ? 1 : 0.97);
        final BoxShadow glow = _decoration(tester).boxShadow!.single;
        expect(glow.color, AstrTone.auroraGreen.color);
        expect(glow.offset, const Offset(0, AstrSpace.f8));
        expect(glow.blurRadius, AstrSpace.f21);
        expect(glow.spreadRadius, -AstrSpace.f8);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(_scale(tester), 1);
        expect(_decoration(tester).boxShadow, isNull);
      });

      testWidgets(
          '${still ? 'glows without lifting' : 'lifts and glows'} under the mouse',
          (WidgetTester tester) async {
        await tester.pumpWidget(
            _host(AstrListRow(title: 'Paris', onPressed: () {}), still: still));
        final Rect rest = _box(tester);
        final TestGesture mouse =
            await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await tester.pump();
        await mouse.moveTo(tester.getCenter(_row));
        await tester.pumpAndSettle();

        expect(_decoration(tester).boxShadow, isNotNull);
        expect(_box(tester).top, rest.top - (still ? 0 : AstrSpace.f2));
      });
    }

    group('timing', () {
      for (final bool still in <bool>[false, true]) {
        testWidgets(
            'lift and squeeze take f13, the glow takes f21, on orbit out${still ? ' (still: glow only)' : ''}',
            (WidgetTester tester) async {
          await tester.pumpWidget(
              _host(AstrListRow(title: 'Paris', onPressed: () {}), still: still));
          final AnimatedScale scale =
              tester.widget<AnimatedScale>(_inside<AnimatedScale>(_row));
          final TweenAnimationBuilder<double> lift = tester
              .widget<TweenAnimationBuilder<double>>(
                  _inside<TweenAnimationBuilder<double>>(_row).first);
          final AnimatedContainer cell = tester
              .widget<AnimatedContainer>(_inside<AnimatedContainer>(_row).first);
          final Duration move = still ? Duration.zero : AstrTime.f13;
          expect(scale.duration, move);
          expect(scale.curve, AstrCurves.orbitOut);
          expect(lift.duration, move);
          expect(lift.curve, AstrCurves.orbitOut);
          expect(cell.duration, AstrTime.f21);
          expect(cell.curve, AstrCurves.orbitOut);
        });
      }

      testWidgets('a row with no callback does not animate at all',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(const AstrListRow(title: 'Paris')));
        expect(
            tester
                .widget<AnimatedContainer>(
                    _inside<AnimatedContainer>(_row).first)
                .duration,
            Duration.zero);
      });

      testWidgets('the squeeze lands within f13 and the glow within f21',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrListRow(
            title: 'Paris', tone: AstrTone.auroraGreen, onPressed: () {})));
        final TestGesture gesture =
            await tester.startGesture(tester.getCenter(_row));
        await tester.pump(kPressTimeout);
        await tester.pump(); // the controllers start on the next frame
        await tester.pump(AstrTime.f13);
        final double squeezed = _box(tester).height;
        await tester.pumpAndSettle();
        expect(squeezed, closeTo(_box(tester).height, 0.01));
        expect(_decoration(tester).boxShadow, isNotNull);

        await gesture.up();
        await tester.pump();
        await tester.pump();
        await tester.pump(AstrTime.f13);
        final double released = _box(tester).height;
        await tester.pump(AstrTime.f21);
        expect(released, closeTo(_box(tester).height, 0.01));
        expect(tester.hasRunningAnimations, isFalse);
        expect(released, greaterThan(squeezed));
      });
    });

    testWidgets(
        'shows a focus ring in its tone from the keyboard and activates',
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrListRow(
          title: 'Paris',
          tone: AstrTone.auroraPink,
          onPressed: () => presses++)));
      AstrFocusRing ring() =>
          tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(_row));
      expect(ring().visible, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ring().visible, isTrue);
      expect(ring().color, AstrTone.auroraPink.color);
      expect(ring().radius, BorderRadius.circular(AstrRadius.f13));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(presses, 1);
    });

    testWidgets(
        'a selected row shows the tone edge and the wash and no pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(
          _host(AstrListRow(title: 'Paris', selected: true, onPressed: () {})));
      expect(find.byType(AstrPill), findsNothing);
      expect(find.text('Selected'), findsNothing);
      final BoxDecoration selected = _decoration(tester);
      expect((selected.border! as Border).top.color, AstrTone.deepSpace.color);

      await tester
          .pumpWidget(_host(AstrListRow(title: 'Paris', onPressed: () {})));
      await tester.pumpAndSettle();
      expect(find.byType(AstrPill), findsNothing);
      final BoxDecoration plain = _decoration(tester);
      expect((plain.border! as Border).top.color, AstrRoles.hair);
      expect((selected.gradient! as LinearGradient).colors,
          isNot((plain.gradient! as LinearGradient).colors));
    });

    testWidgets('a pressable selected row reports selected to assistive technology',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
          _host(AstrListRow(title: 'Paris', selected: true, onPressed: () {})));
      expect(tester.getSemantics(find.text('Paris')),
          containsSemantics(isSelected: true, isButton: true));
      semantics.dispose();
    });

    testWidgets('a static selected row reports selected, an unselected one does not',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const Column(children: <Widget>[
        AstrListRow(title: 'Paris', selected: true),
        AstrListRow(title: 'Lyon'),
      ])));
      expect(tester.getSemantics(find.text('Paris')),
          containsSemantics(isSelected: true, isButton: false));
      expect(tester.getSemantics(find.text('Lyon')),
          containsSemantics(isSelected: false, hasSelectedState: false));
      expect(find.byType(AstrPill), findsNothing);
      semantics.dispose();
    });

    testWidgets('a custom selectedLabel is an explicit opt-in and shows its pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Paris', selected: true, selectedLabel: 'Current')));
      expect(find.widgetWithText(AstrPill, 'Current'), findsOneWidget);
      // Given for a row that is not selected, it draws nothing.
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Paris', selectedLabel: 'Current')));
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets(
        'red mode: selected and unselected differ by semantics, the edge and the wash, with no words',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(Column(children: <Widget>[
        AstrListRow(title: 'Paris', selected: true, onPressed: () {}),
        AstrListRow(title: 'Lyon', onPressed: () {}),
      ])));

      expect(find.text('Selected'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      expect(tester.getSemantics(find.text('Paris')),
          containsSemantics(isSelected: true, isButton: true));
      expect(tester.getSemantics(find.text('Lyon')),
          containsSemantics(isSelected: false, hasSelectedState: false));

      BoxDecoration cellOf(String title) => tester
          .widget<AnimatedContainer>(find
              .descendant(
                  of: find.widgetWithText(AstrListRow, title),
                  matching: find.byType(AnimatedContainer))
              .first)
          .decoration! as BoxDecoration;
      final BoxDecoration paris = cellOf('Paris');
      final BoxDecoration lyon = cellOf('Lyon');
      expect((paris.border! as Border).top.color,
          isNot((lyon.border! as Border).top.color));
      expect((paris.gradient! as LinearGradient).colors,
          isNot((lyon.gradient! as LinearGradient).colors));
      semantics.dispose();
    });

    testWidgets(
        'without callbacks it is static: no button, full opacity, no squeeze',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
          _host(const AstrListRow(title: 'Zone', subtitle: 'Bright suburb')));

      expect(find.descendant(of: _row, matching: find.byType(AstrPressable)),
          findsNothing);
      expect(find.descendant(of: _row, matching: find.byType(AnimatedScale)),
          findsNothing);
      expect(_opacities(tester, _row).every((double o) => o == 1), isTrue);
      expect(tester.getSemantics(find.text('Zone')),
          containsSemantics(isButton: false));

      final TestGesture gesture =
          await tester.startGesture(tester.getCenter(_row));
      await tester.pump(kPressTimeout);
      await tester.pumpAndSettle();
      expect(_decoration(tester).boxShadow, isNull);
      await gesture.up();
      semantics.dispose();
    });

    testWidgets(
        'disabled is drawn at Mag.m2, static or pressable, and ignores taps',
        (WidgetTester tester) async {
      await tester
          .pumpWidget(_host(const AstrListRow(title: 'Zone', enabled: false)));
      expect(_opacities(tester, _row), contains(Mag.m2));

      int presses = 0;
      await tester.pumpWidget(_host(AstrListRow(
          title: 'Paris', enabled: false, onPressed: () => presses++)));
      expect(_opacities(tester, _row), contains(Mag.m2));
      await tester.tap(_row, warnIfMissed: false);
      expect(presses, 0);
    });

    testWidgets('onLongPress fires on a long press',
        (WidgetTester tester) async {
      int longPresses = 0;
      await tester.pumpWidget(
          _host(AstrListRow(title: 'Paris', onLongPress: () => longPresses++)));
      await tester.longPress(_row);
      expect(longPresses, 1);
    });

    testWidgets('icon, leading, trailing and trailingIcon sit in order',
        (WidgetTester tester) async {
      const Key trailing = Key('trailing');
      await tester.pumpWidget(_host(AstrListRow(
        title: 'Paris',
        icon: Icons.place,
        tone: AstrTone.sodiumAirglow,
        trailing:
            const SizedBox.square(key: trailing, dimension: AstrSpace.f13),
        trailingIcon: Icons.chevron_right,
        onPressed: () {},
      )));

      final Icon lead = tester.widget<Icon>(find.byIcon(Icons.place));
      expect(lead.size, AstrSize.icon);
      expect(lead.color, AstrTone.sodiumAirglow.color);
      final Icon chevron =
          tester.widget<Icon>(find.byIcon(Icons.chevron_right));
      expect(chevron.size, AstrSize.iconSmall);
      expect(chevron.color, AstrRoles.muted);

      expect(tester.getCenter(find.byIcon(Icons.place)).dx,
          lessThan(tester.getCenter(find.text('Paris')).dx));
      expect(tester.getCenter(find.byKey(trailing)).dx,
          lessThan(tester.getCenter(find.byIcon(Icons.chevron_right)).dx));
    });

    testWidgets('a leading widget is held in a 55 square',
        (WidgetTester tester) async {
      const Key mark = Key('mark');
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Jupiter', leading: SizedBox.expand(key: mark))));
      expect(
          tester.getSize(find.byKey(mark)), const Size.square(AstrSize.mark));
    });

    // UI-SPEC contract 4: the subtitle shows two lines by default and every
    // line when subtitleMaxLines is null.
    const String longSubtitle = 'Ozone and fine particles are both elevated '
        'tonight. Sensitive groups should limit time outdoors. '
        'The sky stays hazy until the front clears on Thursday morning.';

    testWidgets('the default subtitle clamps at two lines at 200 percent text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(title: 'Air quality', subtitle: longSubtitle),
          2));
      final Text sub = tester.widget<Text>(find.text(longSubtitle));
      expect(sub.maxLines, 2);
      expect(sub.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'subtitleMaxLines null shows the full sentence at 200 percent text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(
              title: 'Air quality',
              subtitle: longSubtitle,
              subtitleMaxLines: null),
          2));
      final Text sub = tester.widget<Text>(find.text(longSubtitle));
      expect(sub.maxLines, isNull);
      expect(sub.overflow, isNull);
      expect(find.text(longSubtitle), findsOneWidget);

      await tester.pumpWidget(_scaledHost(
          const AstrListRow(title: 'Air quality', subtitle: longSubtitle), 2));
      final double clamped = tester.getSize(_row).height;
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(
              title: 'Air quality',
              subtitle: longSubtitle,
              subtitleMaxLines: null),
          2));
      final double full = tester.getSize(_row).height;
      expect(full, greaterThan(clamped),
          reason: 'the unclamped subtitle needs more than two lines');
      expect(tester.takeException(), isNull);
    });

    // Phase 19 (D-14): the title shows one line by default and every line when
    // titleMaxLines is null, so an event name is never cut.
    const String longTitle = 'Perseids meteor shower peak night';

    testWidgets('the default title cuts at one line with an ellipsis',
        (WidgetTester tester) async {
      await tester.pumpWidget(
          _scaledHost(const AstrListRow(title: longTitle), 2));
      final Text title = tester.widget<Text>(find.text(longTitle));
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets('titleMaxLines null shows a four-line title in full at 200 percent text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(title: longTitle, titleMaxLines: null), 2));
      final Text title = tester.widget<Text>(find.text(longTitle));
      expect(title.maxLines, isNull);
      expect(title.overflow, isNull);
      final RenderParagraph paragraph =
          tester.renderObject<RenderParagraph>(find.text(longTitle));
      final int lines = paragraph
          .getBoxesForSelection(const TextSelection(
              baseOffset: 0, extentOffset: longTitle.length))
          .map((TextBox box) => box.top.round())
          .toSet()
          .length;
      expect(lines, greaterThanOrEqualTo(4),
          reason: 'every line of the name is laid out, none dropped');

      await tester.pumpWidget(
          _scaledHost(const AstrListRow(title: longTitle), 2));
      final double clamped = tester.getSize(_row).height;
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(title: longTitle, titleMaxLines: null), 2));
      final double full = tester.getSize(_row).height;
      expect(full, greaterThan(clamped),
          reason: 'the unclamped title needs more than one line');
      expect(tester.takeException(), isNull);
    });

    testWidgets('titleMaxLines 2 allows two lines',
        (WidgetTester tester) async {
      await tester.pumpWidget(_scaledHost(
          const AstrListRow(title: longTitle, titleMaxLines: 2), 2));
      final Text title = tester.widget<Text>(find.text(longTitle));
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });
  });

  group('AstrListRow visibility slot', () {
    // Made-up Objects row values, not a prediction: the tag is one pill, the
    // local window is separate label text, and the row keeps its magnitude pill
    // and chevron.
    const List<AstrRowVisibility> tiers = <AstrRowVisibility>[
      AstrRowVisibility('Excellent', window: 'from 21:40'),
      AstrRowVisibility('Good', window: 'from 21:40'),
      AstrRowVisibility('Fair', window: 'until 04:02'),
      AstrRowVisibility('Poor', window: 'from 03:15'),
      AstrRowVisibility('Very poor', window: 'until 05:10'),
      AstrRowVisibility('Not visible'),
      AstrRowVisibility('Too cloudy'),
    ];

    AstrListRow object(AstrRowVisibility? slot, {VoidCallback? onPressed}) =>
        AstrListRow(
          title: 'Andromeda Galaxy',
          subtitle: 'NGC 224 \u00b7 Galaxy',
          visibility: slot,
          trailing: const AstrPill('Mag 3.4', quiet: true),
          trailingIcon: TablerIcons.chevronRight,
          onPressed: onPressed,
        );

    Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

    testWidgets('a legacy row with no slot draws no tag and no window',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(object(null, onPressed: () {})));
      expect(find.text('Andromeda Galaxy'), findsOneWidget);
      expect(find.text('NGC 224 \u00b7 Galaxy'), findsOneWidget);
      // Only the magnitude pill: the slot adds none.
      expect(find.byType(AstrPill), findsOneWidget);
      expect(find.text('Mag 3.4'), findsOneWidget);
      expect(find.byIcon(TablerIcons.chevronRight), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'draws the tag in the shared pill and the window as separate text, under the subtitle, keeping magnitude and chevron',
        (WidgetTester tester) async {
      await tester.pumpWidget(
          _host(object(tiers[1], onPressed: () {})));
      final Finder tag = find.widgetWithText(AstrPill, 'Good');
      expect(tag, findsOneWidget);
      // The window is its own text, never inside the pill.
      expect(find.descendant(of: tag, matching: find.text('from 21:40')),
          findsNothing);
      expect(find.text('from 21:40'), findsOneWidget);
      expect(tester.widget<Text>(find.text('from 21:40')).style?.fontSize,
          AstrText.labelSm.fontSize);
      // Under the identity subtitle, on the row's own copy column.
      expect(rectOf(tester, tag).top,
          greaterThanOrEqualTo(rectOf(tester, find.text('NGC 224 \u00b7 Galaxy')).bottom));
      expect(find.text('Mag 3.4'), findsOneWidget);
      expect(find.byIcon(TablerIcons.chevronRight), findsOneWidget);
      // No tone: no meaning rests on a hue.
      expect(tester.widget<AstrPill>(tag).tone, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows all five tiers and both reasons', (WidgetTester tester) async {
      for (final AstrRowVisibility slot in tiers) {
        await tester.pumpWidget(_host(object(slot, onPressed: () {})));
        expect(find.widgetWithText(AstrPill, slot.label), findsOneWidget,
            reason: slot.label);
        if (slot.window != null) {
          expect(find.text(slot.window!), findsOneWidget, reason: slot.label);
        }
        expect(tester.takeException(), isNull, reason: slot.label);
      }
      expect(tiers.map((AstrRowVisibility t) => t.label), <String>[
        'Excellent',
        'Good',
        'Fair',
        'Poor',
        'Very poor',
        'Not visible',
        'Too cloudy',
      ]);
    });

    testWidgets(
        'the pending and unavailable states are quiet statement pills, and incomplete weather says clouds are not included',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(object(
          const AstrRowVisibility('Checking visibility', quiet: true),
          onPressed: () {})));
      AstrPill pill = tester.widget<AstrPill>(
          find.widgetWithText(AstrPill, 'Checking visibility'));
      expect(pill.quiet, isTrue);
      expect(pill.info, isTrue);

      await tester.pumpWidget(_host(object(
          const AstrRowVisibility('Brightness unknown', quiet: true),
          onPressed: () {})));
      pill = tester.widget<AstrPill>(
          find.widgetWithText(AstrPill, 'Brightness unknown'));
      expect(pill.quiet, isTrue);

      await tester.pumpWidget(_host(object(
          const AstrRowVisibility('Good',
              window: 'from 21:40', note: 'Clouds not included'),
          onPressed: () {})));
      expect(find.text('Clouds not included'), findsOneWidget);
      expect(find.text('from 21:40'), findsOneWidget);
      // The rated tag is the plain known pill, not the quiet one.
      expect(tester.widget<AstrPill>(find.widgetWithText(AstrPill, 'Good')).quiet,
          isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the row is one control with one spoken name that includes the state and the time once',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(object(
          const AstrRowVisibility('Good',
              window: 'from 21:40', note: 'Clouds not included'),
          onPressed: () {})));
      final SemanticsNode node = tester.getSemantics(_row);
      expect(node.label, contains('Andromeda Galaxy'));
      expect(node.label, contains('Good, from 21:40, Clouds not included'));
      // Said once: the drawn words are not read a second time.
      expect(RegExp('from 21:40').allMatches(node.label).length, 1);
      expect(RegExp('Clouds not included').allMatches(node.label).length, 1);
      expect(RegExp(r'\bGood\b').allMatches(node.label).length, 1);
      expect(find.bySemanticsLabel('Good'), findsNothing);
      // One control: a single button node in the row.
      int buttons = 0;
      void count(SemanticsNode n) {
        if (n.getSemanticsData().flagsCollection.isButton) buttons++;
        n.visitChildren((SemanticsNode c) {
          count(c);
          return true;
        });
      }

      count(node);
      expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
      expect(buttons, 1);
      handle.dispose();
    });

    testWidgets('a static row hears the slot once too, and spoken replaces it',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(object(tiers[2])));
      expect(tester.getSemantics(_row).label, contains('Fair, until 04:02'));

      await tester.pumpWidget(_host(object(const AstrRowVisibility('Good',
          window: 'from 21:40', spoken: 'Good, from 9:40 in the evening'))));
      final String label = tester.getSemantics(_row).label;
      expect(label, contains('Good, from 9:40 in the evening'));
      expect(label, isNot(contains('from 21:40')));
      handle.dispose();
    });

    testWidgets(
        'at 320 wide and 200 percent text the tag, window and note wrap and nothing is clipped',
        (WidgetTester tester) async {
      const AstrRowVisibility slot = AstrRowVisibility('Good',
          window: 'from 21:40', note: 'Clouds not included');
      for (final double scale in <double>[1, 2]) {
        await tester.pumpWidget(MaterialApp(
          builder: (BuildContext context, Widget? app) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: app!),
          home: Scaffold(
              body: Center(
                  child: SizedBox(
                      width: 320, child: object(slot, onPressed: () {})))),
        ));
        expect(tester.takeException(), isNull, reason: 'scale $scale');
        final Rect row = rectOf(tester, _row);
        for (final Finder part in <Finder>[
          find.widgetWithText(AstrPill, 'Good'),
          find.text('from 21:40'),
          find.text('Clouds not included'),
          find.text('Mag 3.4'),
        ]) {
          final Rect box = rectOf(tester, part);
          expect(box.left, greaterThanOrEqualTo(row.left), reason: '$scale');
          expect(box.right, lessThanOrEqualTo(row.right), reason: '$scale');
          expect(box.bottom, lessThanOrEqualTo(row.bottom), reason: '$scale');
        }
        // The note is not a prefix cut: its whole text is in one Text that
        // takes as many lines as it needs.
        final Text note = tester.widget<Text>(find.text('Clouds not included'));
        expect(note.maxLines, isNull);
        expect(note.overflow, isNull);
        expect(find.byIcon(TablerIcons.chevronRight), findsOneWidget);
      }
    });

    testWidgets(
        'the longest tags and windows stay whole and inside the row: 320 wide at 200 percent, 233 wide at the golden-ratio large text',
        (WidgetTester tester) async {
      const List<AstrRowVisibility> longest = <AstrRowVisibility>[
        AstrRowVisibility('Very poor', window: 'until 05:10 tomorrow'),
        AstrRowVisibility('Too cloudy'),
        AstrRowVisibility('Not visible'),
        AstrRowVisibility('Excellent',
            window: 'from 21:40', note: 'Clouds not included'),
        AstrRowVisibility('Checking visibility', quiet: true),
        AstrRowVisibility('Brightness unknown', quiet: true),
      ];
      for (final (double width, double scale) in <(double, double)>[
        (320, 2),
        (AstrLayout.w233, AstrLayout.phi),
      ]) {
        for (final AstrRowVisibility slot in longest) {
          final String reason = '${slot.label} at $width, scale $scale';
          await tester.pumpWidget(MaterialApp(
            builder: (BuildContext context, Widget? app) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: app!),
            home: Scaffold(
                body: Center(
                    child: SizedBox(
                        width: width, child: object(slot, onPressed: () {})))),
          ));
          expect(tester.takeException(), isNull, reason: reason);
          final Rect row = rectOf(tester, _row);
          final Rect tag =
              rectOf(tester, find.widgetWithText(AstrPill, slot.label));
          expect(tag.right, lessThanOrEqualTo(row.right), reason: reason);
          expect(tag.bottom, lessThanOrEqualTo(row.bottom), reason: reason);
          if (!slot.quiet) {
            // A rated tag is one line: its words are not narrower than they
            // need to be, so none is cut.
            final RenderParagraph words =
                tester.renderObject<RenderParagraph>(find.text(slot.label));
            expect(words.size.width,
                greaterThanOrEqualTo(words.getMaxIntrinsicWidth(double.infinity) - 0.5),
                reason: reason);
          }
          for (final String? extra in <String?>[slot.window, slot.note]) {
            if (extra == null) continue;
            final Rect box = rectOf(tester, find.text(extra));
            expect(box.right, lessThanOrEqualTo(row.right), reason: reason);
            expect(box.bottom, lessThanOrEqualTo(row.bottom), reason: reason);
          }
          expect(find.text('Mag 3.4'), findsOneWidget, reason: reason);
          expect(find.byIcon(TablerIcons.chevronRight), findsOneWidget,
              reason: reason);
        }
      }
    });

    testWidgets('a row with the slot is taller at large text, not cut',
        (WidgetTester tester) async {
      const AstrRowVisibility slot = AstrRowVisibility('Good',
          window: 'from 21:40', note: 'Clouds not included');
      await tester.pumpWidget(_scaledHost(object(slot, onPressed: () {}), 1));
      final double normal = tester.getSize(_row).height;
      await tester.pumpWidget(_scaledHost(object(slot, onPressed: () {}), 2));
      expect(tester.getSize(_row).height, greaterThan(normal));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the slot works on a selected static row and keeps its press target',
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(AstrListRow(
        title: 'Andromeda Galaxy',
        visibility: tiers[1],
        selected: true,
        onPressed: () => presses++,
      )));
      await tester.tap(find.widgetWithText(AstrPill, 'Good'));
      expect(presses, 1);
      expect(tester.getSize(_row).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
    });
  });

  // Phase 19 (D-14): the slot's pill takes an optional tone, supplied by the
  // caller; the default stays the untoned tag.
  group('AstrListRow visibility slot tone', () {
    testWidgets('a toned slot draws a pill with that tone',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Perseids',
          visibility: AstrRowVisibility('Good',
              window: 'from 21:40', tone: AstrTone.auroraGreen))));
      final AstrPill tag =
          tester.widget<AstrPill>(find.widgetWithText(AstrPill, 'Good'));
      expect(tag.tone, AstrTone.auroraGreen);
      expect(tag.quiet, isFalse);
      expect(find.text('from 21:40'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the default slot is untoned', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Perseids', visibility: AstrRowVisibility('Good'))));
      expect(tester.widget<AstrPill>(find.widgetWithText(AstrPill, 'Good')).tone,
          isNull);
    });

    testWidgets('a quiet slot ignores the tone', (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrListRow(
          title: 'Perseids',
          visibility: AstrRowVisibility('Checking visibility',
              quiet: true, tone: AstrTone.oxygenAirglow))));
      final AstrPill tag = tester.widget<AstrPill>(
          find.widgetWithText(AstrPill, 'Checking visibility'));
      expect(tag.quiet, isTrue);
      expect(tag.info, isTrue);
      // The pill ignores a tone when quiet: it draws the plain quiet colours.
      final Iterable<Container> toned = tester
          .widgetList<Container>(_inside<Container>(
              find.widgetWithText(AstrPill, 'Checking visibility')))
          .where((Container c) =>
              c.decoration is BoxDecoration &&
              (c.decoration! as BoxDecoration).color ==
                  AstrTone.oxygenAirglow.color.withValues(alpha: Mag.m4));
      expect(toned, isEmpty);
    });

    testWidgets('the spoken reading is unchanged by the tone',
        (WidgetTester tester) async {
      const AstrRowVisibility plain =
          AstrRowVisibility('Good', window: 'from 21:40');
      const AstrRowVisibility toned = AstrRowVisibility('Good',
          window: 'from 21:40', tone: AstrTone.sodiumAirglow);
      expect(toned.heard, plain.heard);
      expect(toned.heard, 'Good, from 21:40');

      Future<void> pumpHeard(WidgetTester tester, AstrRowVisibility slot) =>
          tester.pumpWidget(_host(AstrListRow(
              title: 'Perseids', visibility: slot)));
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpHeard(tester, plain);
      final String before = tester.getSemantics(_row).label;
      await pumpHeard(tester, toned);
      expect(tester.getSemantics(_row).label, before);
      expect(before, contains('Good, from 21:40'));
      handle.dispose();
    });
  });

  // Not a check. With ASTR_CAPTURE_DIR set, the row variants of the visibility
  // slot are drawn with the real fonts at 320 wide and at 390 wide, at 100 and
  // 200 percent text, and once under the Red Mode multiply, and written as PNG
  // files so they can be looked at. They are fixtures, not a device.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures',
      skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false,
      () {
    final GlobalKey frame = GlobalKey();
    const List<AstrRowVisibility> all = <AstrRowVisibility>[
      AstrRowVisibility('Excellent', window: 'from 21:40'),
      AstrRowVisibility('Good', window: 'from 21:40'),
      AstrRowVisibility('Fair', window: 'until 04:02'),
      AstrRowVisibility('Poor', window: 'from 03:15'),
      AstrRowVisibility('Very poor', window: 'until 05:10'),
      AstrRowVisibility('Not visible'),
      AstrRowVisibility('Too cloudy'),
      AstrRowVisibility('Good', window: 'from 21:40', note: 'Clouds not included'),
      AstrRowVisibility('Checking visibility', quiet: true),
      AstrRowVisibility('Brightness unknown', quiet: true),
    ];
    for (final (String name, double width, double scale, bool red) in <(String, double, double, bool)>[
      ('390-100', 390, 1, false),
      ('320-100', 320, 1, false),
      ('320-200', 320, 2, false),
      ('320-200-red', 320, 2, true),
    ]) {
      testWidgets('the visibility rows at $name', (WidgetTester tester) async {
        await tester.runAsync(() async {
          Future<void> load(String family, List<String> assets) async {
            final FontLoader loader = FontLoader(family);
            for (final String a in assets) {
              loader.addFont(rootBundle.load(a));
            }
            await loader.load();
          }

          await load('Satoshi', <String>[
            'assets/fonts/Satoshi-Bold.ttf',
            'assets/fonts/Satoshi-Medium.ttf',
            'assets/fonts/Satoshi-Regular.ttf',
            'assets/fonts/Satoshi-Light.ttf',
          ]);
          await load('packages/tabler_icons_plus/tabler-icons',
              <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
        });
        tester.view.physicalSize = Size(width, 4800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Widget rows = Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: <Widget>[
          for (final AstrRowVisibility slot in all)
            AstrListRow(
              title: 'Andromeda Galaxy',
              subtitle: 'NGC 224 \u00b7 Galaxy',
              visibility: slot,
              trailing: const AstrPill('Mag 3.4', quiet: true),
              trailingIcon: TablerIcons.chevronRight,
              onPressed: () {},
            ),
          const AstrListRow(title: 'Legacy row, no slot', subtitle: 'NGC 224 \u00b7 Galaxy'),
        ]);
        if (red) {
          rows = ColorFiltered(
              colorFilter: ColorFilter.mode(AstrColors.oxygenAirglow[500]!, BlendMode.multiply),
              child: rows);
        }
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (BuildContext context, Widget? app) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: app!),
          home: Scaffold(
              backgroundColor: AstrRoles.ink,
              body: SingleChildScrollView(
                  child: RepaintBoundary(
                      key: frame,
                      child: Container(color: AstrRoles.ink, padding: const EdgeInsets.all(8), child: rows)))),
        ));
        await tester.pump(const Duration(milliseconds: 600));
        final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
        await tester.runAsync(() async {
          final ui.Image image = await boundary.toImage(pixelRatio: 2);
          final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(captureDir!).createSync(recursive: true);
          File('$captureDir/rows-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        tester.takeException();
      });
    }
  });

  group('AstrDisclosureRow', () {
    // Made-up values, as on the List row page: no orbit or prediction.
    const String when = 'Tue 22 Dec, 19:41';
    const String facts =
        'Maximum altitude 48° · SW to NE · Forecast cloud cover 20%';
    const String heard =
        'Maximum altitude 48 degrees, south-west to north-east, forecast cloud cover 20 percent';
    const String show = 'Show pass details for Tue 22 Dec, 19:41';
    const String hide = 'Hide pass details for Tue 22 Dec, 19:41';
    const Widget details = AstrReadoutGrid(children: <Widget>[
      AstrReadout(
          label: 'Pass starts',
          value: '19:41',
          detail: 'SW',
          spokenDetail: 'south-west',
          wrap: true),
      AstrReadout(
          label: 'Peak',
          value: '19:44',
          detail: 'SE',
          spokenDetail: 'south-east',
          wrap: true),
    ]);

    Widget sample({Widget? note}) {
      bool expanded = false;
      return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) =>
              SingleChildScrollView(
                  child: AstrDisclosureRow(
                title: when,
                subtitle: facts,
                spokenSubtitle: heard,
                detailsName: 'pass details for Tue 22 Dec, 19:41',
                expanded: expanded,
                onExpandedChanged: (bool value) =>
                    setState(() => expanded = value),
                details: details,
                note: note,
              )));
    }

    String label(WidgetTester tester) => tester.getSemantics(_row).label;

    testWidgets('opens and closes in place, and reports the expanded state',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(sample()));
      expect(find.byType(AstrReadout), findsNothing);
      expect(find.byIcon(TablerIcons.chevronDown), findsOneWidget);
      expect(
          tester.getSemantics(_row),
          containsSemantics(
              isButton: true,
              hasExpandedState: true,
              isExpanded: false,
              hasTapAction: true));
      expect(label(tester), startsWith(show));
      expect(label(tester), contains(when));
      expect(label(tester), contains(heard));
      expect(label(tester), isNot(contains('°')));

      await tester.tap(_row);
      await tester.pumpAndSettle();
      expect(find.byType(AstrReadout), findsNWidgets(2));
      expect(find.byIcon(TablerIcons.chevronUp), findsOneWidget);
      expect(tester.getSemantics(_row),
          containsSemantics(hasExpandedState: true, isExpanded: true));
      expect(label(tester), startsWith(hide));
      expect(find.bySemanticsLabel(RegExp('south-west')), findsWidgets);
      expect(tester.getTopLeft(find.byType(AstrReadoutGrid)).dy,
          _box(tester).bottom + AstrSpace.f8);

      await tester.tap(_row);
      await tester.pumpAndSettle();
      expect(find.byType(AstrReadout), findsNothing);
      handle.dispose();
    });

    testWidgets('Enter and Space toggle it and the focus stays on the row',
        (WidgetTester tester) async {
      tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await tester.pumpWidget(_host(sample()));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      bool ring() =>
          tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(_row)).visible;
      expect(ring(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(AstrReadoutGrid), findsOneWidget);
      expect(ring(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.byType(AstrReadoutGrid), findsNothing);
      expect(ring(), isTrue);
    });

    testWidgets('the details appear at once under reduced motion',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(sample(), still: true));
      final TestGesture press = await tester.startGesture(tester.getCenter(_row));
      await tester.pump(AstrTime.f21);
      expect(_scale(tester), 1);
      await press.up();
      await tester.pump();
      expect(find.byType(AstrReadoutGrid), findsOneWidget);
      final Rect first = tester.getRect(find.byType(AstrReadoutGrid));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(AstrReadoutGrid)), first);
    });

    testWidgets('at 320 wide and 200 percent text nothing is cut',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (BuildContext context, Widget? app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: app!),
        home: Scaffold(
            body: sample(
                note: const AstrPill('In progress at window start',
                    quiet: true, info: true))),
      ));
      await tester.tap(_row);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final String text in <String>[
        when,
        facts,
        'Pass starts',
        '19:41',
        'SW',
        'In progress at window start',
      ]) {
        // A spoken form wraps the paragraph in semantics, so take the RichText.
        final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
                of: find.text(text), matching: find.byType(RichText)));
        expect(paragraph.didExceedMaxLines, isFalse, reason: text);
        expect(tester.getRect(find.text(text)).right, lessThanOrEqualTo(320),
            reason: text);
      }
      expect(tester.widget<Text>(find.text(when)).maxLines, isNull);
      expect(tester.widget<Text>(find.text(facts)).maxLines, isNull);
      expect(_box(tester).height, greaterThanOrEqualTo(AstrSize.touchTarget));
    });

    testWidgets('the note shows closed and open, under whichever comes last',
        (WidgetTester tester) async {
      const AstrPill note =
          AstrPill('In progress at window start', quiet: true, info: true);
      await tester.pumpWidget(_host(sample(note: note)));
      expect(find.byWidget(note), findsOneWidget);
      expect(tester.getTopLeft(find.byWidget(note)).dy,
          greaterThan(_box(tester).bottom));
      await tester.tap(_row);
      await tester.pumpAndSettle();
      expect(find.byWidget(note), findsOneWidget);
      expect(tester.getTopLeft(find.byWidget(note)).dy,
          greaterThan(tester.getRect(find.byType(AstrReadoutGrid)).bottom));
    });

    testWidgets(
        'an update under the same key keeps the focus and the open details, under reduced motion at 200 percent text',
        (WidgetTester tester) async {
      tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.automatic);
      bool expanded = false;
      String cloud = 'Forecast cloud cover 20%';
      late StateSetter update;
      await tester.pumpWidget(MaterialApp(
        builder: (BuildContext context, Widget? app) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true),
            child: app!),
        home: Scaffold(
          body: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
            update = setState;
            return SingleChildScrollView(
                child: AstrDisclosureRow(
              key: const ValueKey<String>('pass-1'),
              title: when,
              subtitle: cloud,
              detailsName: 'pass details for $when',
              expanded: expanded,
              onExpandedChanged: (bool value) =>
                  setState(() => expanded = value),
              details: details,
            ));
          }),
        ),
      ));
      bool ring() =>
          tester.widget<AstrFocusRing>(_inside<AstrFocusRing>(_row)).visible;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(AstrReadoutGrid), findsOneWidget);

      update(() => cloud = 'Forecast cloud cover 60%');
      await tester.pumpAndSettle();
      expect(find.text('Forecast cloud cover 60%'), findsOneWidget);
      expect(find.byType(AstrReadoutGrid), findsOneWidget);
      expect(ring(), isTrue);
      expect(_scale(tester), 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a row that discloses nothing keeps its one-line title and reports no expanded state',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
          _host(AstrListRow(title: 'London', onPressed: () {})));
      expect(tester.widget<Text>(find.text('London')).maxLines, 1);
      expect(tester.getSemantics(_row),
          containsSemantics(hasExpandedState: false));
      handle.dispose();
    });

    testWidgets('a readout hears its spoken value, and wraps only when asked',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const Column(children: <Widget>[
        AstrReadout(
            label: 'Maximum altitude', value: '48°', spokenValue: '48 degrees'),
        AstrReadout(label: 'Cloud', value: '12%', wrap: true),
      ])));
      expect(tester.getSemantics(find.byType(AstrReadout).first).label,
          allOf(contains('48 degrees'), isNot(contains('48°'))));
      expect(tester.widget<Text>(find.text('48°')).maxLines, 1);
      expect(tester.widget<Text>(find.text('12%')).maxLines, isNull);
      expect(tester.widget<Text>(find.text('Cloud')).maxLines, isNull);
      handle.dispose();
    });
  });

  group('AstrChoiceGroup', () {
    const List<AstrChoice<int>> choices = <AstrChoice<int>>[
      AstrChoice<int>(value: 1, label: '1'),
      AstrChoice<int>(value: 2, label: '2'),
      AstrChoice<int>(value: 3, label: '3'),
    ];

    testWidgets('marks exactly one choice selected, visually and in semantics',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AstrChoiceGroup<int>(
          choices: choices, selected: 2, onSelected: (_) {})));

      final List<AstrGlassButton> buttons = tester
          .widgetList<AstrGlassButton>(find.byType(AstrGlassButton))
          .toList();
      expect(buttons, hasLength(3));
      expect(buttons.where((AstrGlassButton b) => b.selected), hasLength(1));
      expect(buttons.singleWhere((AstrGlassButton b) => b.selected).label, '2');
      for (final AstrGlassButton b in buttons) {
        expect(b.variant, AstrButtonVariant.glass);
        expect(b.compact, isTrue);
      }

      expect(
          tester.getSemantics(find.text('2')),
          containsSemantics(
              isSelected: true,
              isInMutuallyExclusiveGroup: true,
              isButton: true));
      expect(
          tester.getSemantics(find.text('1')),
          containsSemantics(
              isSelected: false, isInMutuallyExclusiveGroup: true));
      semantics.dispose();
    });

    testWidgets('tapping a choice reports its value; each tap area is 55 tall',
        (WidgetTester tester) async {
      final List<int> picked = <int>[];
      await tester.pumpWidget(_host(AstrChoiceGroup<int>(
          choices: choices, selected: 2, onSelected: picked.add)));

      for (final Element e in find.byType(AstrHitTarget).evaluate()) {
        expect(tester.getSize(find.byWidget(e.widget)).height,
            greaterThanOrEqualTo(AstrSize.touchTarget));
      }
      await tester.tap(find.text('3'));
      expect(picked, <int>[3]);
      // The hit area's margin, above the drawn button, picks it too.
      await tester.tapAt(
          tester.getTopLeft(find.widgetWithText(AstrHitTarget, '1')) +
              const Offset(AstrSpace.f21, AstrSpace.f3));
      expect(picked, <int>[3, 1]);
    });

    testWidgets('a Wrap by default, a horizontal list with scroll',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(AstrChoiceGroup<int>(
          choices: choices, selected: null, onSelected: (_) {})));
      expect(tester.widget<Wrap>(find.byType(Wrap)).spacing, AstrSpace.f8);
      expect(find.byType(ListView), findsNothing);
      expect(
          tester
              .widgetList<AstrGlassButton>(find.byType(AstrGlassButton))
              .where((AstrGlassButton b) => b.selected),
          isEmpty);

      final List<AstrChoice<int>> many = <AstrChoice<int>>[
        for (int i = 0; i < 13; i++)
          AstrChoice<int>(value: i, label: 'Night $i'),
      ];
      await tester.pumpWidget(_host(AstrChoiceGroup<int>(
          choices: many, selected: 0, scroll: true, onSelected: (_) {})));
      final ListView list = tester.widget<ListView>(find.byType(ListView));
      expect(list.scrollDirection, Axis.horizontal);
      expect(find.text('Night 12'), findsNothing);
      await tester.drag(find.byType(ListView),
          const Offset(-AstrSpace.f144 * AstrSpace.f13, 0));
      await tester.pumpAndSettle();
      expect(find.text('Night 12'), findsOneWidget);
    });
  });

  group('AstrReadout', () {
    testWidgets(
        'an info button replaces the badge and icon, taps from a 55 square, keeps the cell height and is a named button',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int taps = 0;
      await tester.pumpWidget(_host(const SizedBox(
          width: 200,
          child: Column(children: <Widget>[
            AstrReadout(label: 'HAZE', value: '0.12', detail: 'No dimming', badge: 'AOD'),
          ]))));
      final double plain = tester.getSize(find.byType(AstrReadout)).height;
      await tester.pumpWidget(_host(SizedBox(
          width: 200,
          child: AstrReadout(
              label: 'HAZE',
              value: '0.12',
              detail: 'No dimming',
              badge: 'AOD',
              infoLabel: 'About haze',
              onInfo: () => taps++))));
      expect(find.text('AOD'), findsNothing, reason: 'the info button takes the badge place');
      expect(find.byIcon(TablerIcons.infoCircle), findsOneWidget);
      expect(tester.getSize(find.byType(AstrReadout)).height, plain,
          reason: 'the 55 hit area adds no height');
      final Rect cell = tester.getRect(find.byType(AstrReadout));
      await tester.tapAt(Offset(cell.right - 10, cell.top + 10));
      expect(taps, 1);
      expect(tester.getSemantics(find.byType(AstrReadout)).label, contains('About haze'));
      await tester.pumpWidget(_host(SizedBox(
          width: 200,
          child: AstrReadout(
              label: 'HAZE', state: AstrDataState.loading, infoLabel: 'About haze', onInfo: () => taps++))));
      expect(find.byIcon(TablerIcons.infoCircle), findsNothing, reason: 'loading draws no info button');
      semantics.dispose();
    });

    testWidgets(
        'shows the label, value, detail and a meter lit to its fraction',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'SEEING',
          value: '8',
          detail: 'Good',
          meter: 0.8,
          icon: Icons.visibility)));

      expect(tester.widget<Text>(find.text('SEEING')).style, AstrText.labelSm);
      expect(tester.widget<Text>(find.text('8')).style, AstrText.title);
      expect(tester.widget<Text>(find.text('Good')).style, AstrText.labelSm);
      final Icon icon = tester.widget<Icon>(find.byIcon(Icons.visibility));
      expect(icon.size, AstrSize.iconSmall);
      expect(icon.color, AstrRoles.muted);

      final FractionallySizedBox lit = tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox));
      expect(lit.widthFactor, 0.8);
      final ShapeDecoration fill = tester
          .widget<DecoratedBox>(find.descendant(
              of: find.byType(FractionallySizedBox),
              matching: find.byType(DecoratedBox)))
          .decoration as ShapeDecoration;
      expect(fill.color, AstrRoles.accent);
      expect(fill.shadows, AstrRoles.glow);

      final BoxDecoration cell = tester
          .widget<Container>(find
              .descendant(
                  of: find.byType(AstrReadout),
                  matching: find.byType(Container))
              .first)
          .decoration! as BoxDecoration;
      expect(cell.boxShadow, isNull);
      expect((cell.border! as Border).top.color, AstrRoles.hair);
    });

    testWidgets('loading shows a spinner and no value or meter',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'SEEING',
          value: '8',
          meter: 0.8,
          state: AstrDataState.loading)));
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('8'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsNothing);
    });

    testWidgets('unavailable says so with the detail and no meter',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
        label: 'SEEING',
        value: '8',
        detail: 'No forecast',
        meter: 0.8,
        state: AstrDataState.unavailable,
      )));
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('No forecast'), findsOneWidget);
      expect(find.text('8'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsNothing);
    });

    testWidgets('stale keeps the value and shows the age, or Stale',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'CLOUD',
          value: '21%',
          detail: '2 h ago',
          state: AstrDataState.stale)));
      expect(find.text('21%'), findsOneWidget);
      expect(find.text('2 h ago'), findsOneWidget);

      await tester.pumpWidget(_host(const AstrReadout(
          label: 'CLOUD', value: '21%', state: AstrDataState.stale)));
      expect(find.text('Stale'), findsOneWidget);
    });

    testWidgets('a badge is a compact pill at the end of the head, with no icon',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'VISIBILITY',
          badge: 'Zone 3',
          value: 'Rural Sky',
          detail: '21.50 MPSAS',
          icon: Icons.visibility)));
      final Finder pill = find.widgetWithText(AstrPill, 'Zone 3');
      expect(pill, findsOneWidget);
      expect(tester.widget<AstrPill>(pill).compact, isTrue);
      expect(find.byIcon(Icons.visibility), findsNothing);
      final Rect cell = tester.getRect(find.byType(AstrReadout));
      expect(tester.getTopRight(find.text('VISIBILITY')).dx,
          lessThanOrEqualTo(tester.getTopLeft(pill).dx));
      expect(tester.getTopRight(pill).dx,
          closeTo(cell.right - AstrSpace.f13 - AstrSize.hairline, 1));
    });

    testWidgets('an icon shows when there is no badge',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'HUMIDITY', value: '40%', icon: Icons.water_drop)));
      expect(find.byIcon(Icons.water_drop), findsOneWidget);
      expect(find.byType(AstrPill), findsNothing);
    });

    for (final AstrDataState state in <AstrDataState>[
      AstrDataState.loading,
      AstrDataState.unavailable
    ]) {
      testWidgets('the badge is hidden while $state and the icon shows instead',
          (WidgetTester tester) async {
        await tester.pumpWidget(_host(AstrReadout(
            label: 'VISIBILITY',
            badge: 'Zone 3',
            icon: Icons.visibility,
            bars: 3,
            state: state)));
        expect(find.byType(AstrPill), findsNothing);
        expect(find.byIcon(Icons.visibility), findsOneWidget);
        expect(find.byType(AstrRatingBars), findsNothing);
      });
    }

    testWidgets('bars draw the rating, read as n of 5, and no meter track',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(
          const AstrReadout(label: 'VISIBILITY', value: 'Rural Sky', bars: 3)));
      final AstrRatingBars bars =
          tester.widget<AstrRatingBars>(find.byType(AstrRatingBars));
      expect(bars.lit, 3);
      expect(find.byType(FractionallySizedBox), findsNothing);
      expect(tester.getSemantics(find.byType(AstrReadout)).label,
          contains('3 of 5'));
      semantics.dispose();
    });

    testWidgets('bars win over a meter when both are given',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'VISIBILITY', value: 'Rural Sky', meter: 0.5, bars: 2)));
      expect(find.byType(AstrRatingBars), findsOneWidget);
      expect(find.byType(FractionallySizedBox), findsNothing);
    });

    testWidgets('a readout with a badge is as tall as one with an icon, at 100 and 200 percent text',
        (WidgetTester tester) async {
      for (final double scale in <double>[1, 2]) {
        await tester.pumpWidget(_scaledHost(
            const AstrReadout(
                label: 'VISIBILITY',
                icon: Icons.visibility,
                value: 'Rural Sky',
                detail: '21.50 MPSAS',
                bars: 3),
            scale));
        final double withIcon = tester.getSize(find.byType(AstrReadout)).height;
        await tester.pumpWidget(_scaledHost(
            const AstrReadout(
                label: 'VISIBILITY',
                badge: 'Zone 3',
                value: 'Rural Sky',
                detail: '21.50 MPSAS',
                bars: 3),
            scale));
        final double withBadge = tester.getSize(find.byType(AstrReadout)).height;
        expect(withBadge, withIcon, reason: 'text scale $scale');
        expect(tester.takeException(), isNull);
      }
    });

    // UI-SPEC contract 3: the opt-in placeholder for the unavailable state.
    testWidgets(
        'placeholder draws -- in the title style with the badge, and no detail, meter or bars',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
        label: 'AIR QUALITY',
        badge: 'US AQI',
        value: '42',
        detail: 'Good',
        meter: 0.4,
        bars: 3,
        icon: Icons.air,
        state: AstrDataState.unavailable,
        placeholder: '--',
      )));
      expect(find.text('--'), findsOneWidget);
      expect(tester.widget<Text>(find.text('--')).style, AstrText.title);
      expect(find.widgetWithText(AstrPill, 'US AQI'), findsOneWidget);
      expect(find.byIcon(Icons.air), findsNothing);
      expect(find.text('Unavailable'), findsNothing);
      expect(find.text('Good'), findsNothing);
      expect(find.text('42'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsNothing);
      expect(find.byType(AstrRatingBars), findsNothing);
    });

    testWidgets(
        'without placeholder the unavailable readout still says Unavailable with its detail',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
        label: 'AIR QUALITY',
        badge: 'US AQI',
        value: '42',
        detail: 'No forecast',
        icon: Icons.air,
        state: AstrDataState.unavailable,
      )));
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('No forecast'), findsOneWidget);
      expect(find.text('--'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      expect(find.byIcon(Icons.air), findsOneWidget);
    });

    testWidgets('a placeholder changes nothing in the data, loading or stale states',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const AstrReadout(
          label: 'AIR QUALITY',
          value: '42',
          detail: 'Good',
          meter: 0.4,
          placeholder: '--')));
      expect(find.text('42'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('--'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsOneWidget);

      await tester.pumpWidget(_host(const AstrReadout(
          label: 'AIR QUALITY',
          value: '42',
          state: AstrDataState.loading,
          placeholder: '--')));
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('--'), findsNothing);

      await tester.pumpWidget(_host(const AstrReadout(
          label: 'AIR QUALITY',
          value: '42',
          detail: '2 h ago',
          state: AstrDataState.stale,
          placeholder: '--')));
      expect(find.text('42'), findsOneWidget);
      expect(find.text('2 h ago'), findsOneWidget);
      expect(find.text('--'), findsNothing);
    });

    testWidgets(
        'the placeholder readout merges into one label: label, badge and dash',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const AstrReadout(
        label: 'AIR QUALITY',
        badge: 'US AQI',
        state: AstrDataState.unavailable,
        placeholder: '--',
      )));
      final String label = tester.getSemantics(find.byType(AstrReadout)).label;
      expect(label, contains('AIR QUALITY'));
      expect(label, contains('US AQI'));
      expect(label, contains('--'));
      semantics.dispose();
    });

    // Backstop edge: the detail clips at two lines at large text (existing
    // behaviour) while a screen reader hears it in full.
    testWidgets(
        'Unhealthy for Sensitive Groups is spoken in full at 200 percent text',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_scaledHost(
          const AstrReadout(
              label: 'AIR QUALITY',
              badge: 'US AQI',
              value: '132',
              detail: 'Unhealthy for Sensitive Groups',
              meter: 0.3),
          2));
      expect(tester.takeException(), isNull);
      expect(
          tester.getSemantics(find.byType(AstrReadout)).label,
          contains('Unhealthy for Sensitive Groups'));
      final Text detail =
          tester.widget<Text>(find.text('Unhealthy for Sensitive Groups'));
      expect(detail.maxLines, 2);
      semantics.dispose();
    });
  });

  group('AstrReadoutGrid', () {
    test(
        'columns = floor((w + 8) / (144 + 8)), clamped to 1 and the child count',
        () {
      expect(AstrReadoutGrid.columnsFor(320, 6), 2);
      expect(AstrReadoutGrid.columnsFor(AstrLayout.w377, 6), 2);
      expect(AstrReadoutGrid.columnsFor(AstrLayout.w610, 6), 4);
      expect(AstrReadoutGrid.columnsFor(AstrLayout.w610, 3), 3);
      expect(AstrReadoutGrid.columnsFor(AstrSpace.f89, 6), 1);
    });

    for (final (double width, int columns) in <(double, int)>[
      (320, 2),
      (AstrLayout.w377, 2),
      (AstrLayout.w610, 4)
    ]) {
      testWidgets('lays out $columns columns at $width, 8 apart',
          (WidgetTester tester) async {
        tester.view.physicalSize = const Size(AstrLayout.w987, AstrLayout.w987);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_host(
          AstrReadoutGrid(children: <Widget>[
            for (int i = 0; i < 5; i++) AstrReadout(label: 'L$i', value: '$i'),
          ]),
          width: width,
        ));

        final List<Rect> cells = <Rect>[
          for (int i = 0; i < 5; i++)
            tester.getRect(find.widgetWithText(AstrReadout, 'L$i')),
        ];
        final double cellWidth =
            (width - AstrSpace.f8 * (columns - 1)) / columns;
        for (final Rect r in cells) {
          expect(r.width, closeTo(cellWidth, 0.001));
        }
        // The first row holds `columns` cells; the next one starts a new row.
        for (int i = 1; i < columns; i++) {
          expect(cells[i].top, cells[0].top);
          expect(
              cells[i].left - cells[i - 1].right, closeTo(AstrSpace.f8, 0.001));
        }
        expect(cells[columns].top, cells[0].bottom + AstrSpace.f8);
        expect(cells[columns].left, cells[0].left);
      });
    }
  });
}
