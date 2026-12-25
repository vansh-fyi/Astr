// Guidance card (website/content/components/guidance-card.mdx). The card is the
// naked-eye verdict on plain glass: the mark and the verdict word, one reason
// line and at most one quiet info pill. Six states are distinct: loading, rated,
// no window, cloud-only, unavailable and unknown brightness. "No window" and
// "Too cloudy" are never the same words or the same mark. A verdict cell with no
// verdict draws `--:--` and is read as "No verdict". The Retry is the small
// replay icon beside the pill, once, and only where trying again can recover.
// Narrow width and 200 percent text wrap and never scroll sideways. Every value
// here is made up: nothing is observed or predicted.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_guidance.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

Widget _host(Widget child,
        {double width = AstrLayout.w377, double scale = 1}) =>
    MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
              width: width, child: SingleChildScrollView(child: child)),
        ),
      ),
    );

const String _limit = 'against tonight\u2019s limit of about 4.5 here.';

AstrGuidanceCard _loading() =>
    const AstrGuidanceCard(state: AstrGuidanceState.loading);
AstrGuidanceCard _visible({
  AstrGuidanceMark mark = AstrGuidanceMark.eye,
  String verdict = 'Visible now',
  String? note,
  String? spokenNote,
  VoidCallback? onRetry,
  bool busy = false,
}) =>
    AstrGuidanceCard(
      state: AstrGuidanceState.rated,
      mark: mark,
      verdict: verdict,
      reason: 'Magnitude 3.4 $_limit At 62\u00b0 in the south.',
      note: note,
      spokenNote: spokenNote,
      onRetry: onRetry,
      retryLabel: 'Retry cloud forecast',
      retryBusy: busy,
      busyText: 'Loading cloud forecast',
    );
AstrGuidanceCard _noWindow() => const AstrGuidanceCard(
      state: AstrGuidanceState.noWindow,
      verdict: 'Not observable tonight',
      reason:
          'Magnitude 7.1 is fainter than tonight\u2019s limit of about 4.5 here.',
    );
AstrGuidanceCard _cloudy() => const AstrGuidanceCard(
      state: AstrGuidanceState.cloudOnly,
      verdict: 'Too cloudy',
      reason:
          'Magnitude 3.4 is within tonight\u2019s limit of about 4.5 here, but forecast clouds cover all of the clear window.',
    );
AstrGuidanceCard _unavailable({VoidCallback? onRetry, bool busy = false}) =>
    AstrGuidanceCard(
      state: AstrGuidanceState.unavailable,
      note: 'Guidance calculation unavailable',
      onRetry: onRetry,
      retryLabel: 'Retry guidance',
      retryBusy: busy,
    );
AstrGuidanceCard _unknown() => const AstrGuidanceCard(
      state: AstrGuidanceState.unknownBrightness,
      reason: 'Peaks at 62\u00b0 in the south at 23:40.',
      spokenNote: 'Brightness unknown. No naked-eye verdict',
    );

final Finder _pill = find.byType(AstrPill);
final Finder _retry = find.byType(AstrBusyAction);
final Finder _card = find.byType(AstrGuidanceCard);

/// Every glyph the card draws, as the icon data its widgets hold.
List<IconData> _icons(WidgetTester tester) => tester
    .widgetList<Icon>(find.descendant(of: _card, matching: find.byType(Icon)))
    .map((Icon i) => i.icon!)
    .toList();

void main() {
  group('guidance card states', () {
    testWidgets('loading: --:-- with the spinner and the one loading pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_loading()));
      expect(find.text('--:--'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(_pill, findsOneWidget);
      expect(find.text('Loading guidance'), findsOneWidget);
      expect(_retry, findsNothing);
      expect(_icons(tester), <IconData>[TablerIcons.infoCircle]);
    });

    testWidgets(
        'rated: the eye, the verdict and the evidence; no pill when nothing is unknown',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_visible()));
      expect(find.text('Visible now'), findsOneWidget);
      expect(find.textContaining('Magnitude 3.4 $_limit'), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      expect(_pill, findsNothing);
      expect(_retry, findsNothing);
      expect(_icons(tester), <IconData>[TablerIcons.eye]);
    });

    testWidgets('rated at a later time: the clock in place of the eye',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          _visible(mark: AstrGuidanceMark.clock, verdict: 'Best at 23:40')));
      expect(find.text('Best at 23:40'), findsOneWidget);
      expect(_icons(tester), <IconData>[TablerIcons.clock]);
    });

    testWidgets('no window: the eye-off, the verdict and the evidence',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_noWindow()));
      expect(find.text('Not observable tonight'), findsOneWidget);
      expect(find.textContaining('fainter than tonight'), findsOneWidget);
      expect(_pill, findsNothing);
      expect(_icons(tester), <IconData>[TablerIcons.eyeOff]);
    });

    testWidgets(
        'cloud-only: the cloud and Too cloudy, never the no-window words or mark',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_cloudy()));
      expect(find.text('Too cloudy'), findsOneWidget);
      expect(find.textContaining('forecast clouds cover'), findsOneWidget);
      expect(find.text('Not observable tonight'), findsNothing);
      expect(_pill, findsNothing);
      expect(_icons(tester), <IconData>[TablerIcons.cloud]);
    });

    testWidgets('unavailable: --:-- and the one pill that says why',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_unavailable()));
      expect(find.text('--:--'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNothing);
      expect(find.text('Guidance calculation unavailable'), findsOneWidget);
      expect(_pill, findsOneWidget);
      expect(_retry, findsNothing);
    });

    testWidgets('unknown brightness: --:--, timing only and its own pill words',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_unknown()));
      expect(find.text('--:--'), findsOneWidget);
      expect(find.text('Peaks at 62\u00b0 in the south at 23:40.'),
          findsOneWidget);
      expect(find.text('Brightness unknown \u00b7 No naked-eye verdict'),
          findsOneWidget);
      expect(_pill, findsOneWidget);
      expect(find.text('Visible now'), findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
    });

    testWidgets('the three results are three different outcomes',
        (WidgetTester tester) async {
      final List<String> verdicts = <String>[];
      final List<IconData> marks = <IconData>[];
      for (final AstrGuidanceCard card in <AstrGuidanceCard>[
        _visible(),
        _noWindow(),
        _cloudy(),
      ]) {
        await tester.pumpWidget(_host(card));
        verdicts.add(card.verdict!);
        marks.add(_icons(tester).single);
      }
      expect(verdicts.toSet().length, 3);
      expect(marks.toSet().length, 3);
    });

    testWidgets('the card is one plain glass card with no glow',
        (WidgetTester tester) async {
      for (final AstrGuidanceCard card in <AstrGuidanceCard>[
        _loading(),
        _visible(),
        _noWindow(),
        _cloudy(),
        _unavailable(),
        _unknown(),
      ]) {
        await tester.pumpWidget(_host(card));
        expect(find.byType(AstrGlassCard), findsOneWidget);
        expect(find.byType(AstrGlassButton), findsNothing);
        expect(_pill.evaluate().length, lessThanOrEqualTo(1));
      }
    });

    testWidgets(
        'a state with a verdict needs its words; an unavailable card needs its pill',
        (WidgetTester tester) async {
      expect(() => AstrGuidanceCard(state: AstrGuidanceState.rated),
          throwsAssertionError);
      expect(() => AstrGuidanceCard(state: AstrGuidanceState.cloudOnly),
          throwsAssertionError);
      expect(() => AstrGuidanceCard(state: AstrGuidanceState.unavailable),
          throwsAssertionError);
    });
  });

  group('guidance card words for assistive technology', () {
    testWidgets('one labelled group, Observing guidance',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(_visible()));
      expect(find.bySemanticsLabel('Observing guidance'), findsOneWidget);
      expect(tester.getSemantics(_card).label, 'Observing guidance');
      handle.dispose();
    });

    testWidgets(
        'a cell with no verdict is read as No verdict, never as characters',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      for (final AstrGuidanceCard card in <AstrGuidanceCard>[
        _unavailable(),
        _unknown(),
      ]) {
        await tester.pumpWidget(_host(card));
        expect(find.bySemanticsLabel('No verdict'), findsOneWidget);
        expect(find.bySemanticsLabel('--:--'), findsNothing);
      }
      handle.dispose();
    });

    testWidgets(
        'loading is read once, by the spinner; the placeholder is silent',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(_loading()));
      expect(find.bySemanticsLabel('No verdict'), findsNothing);
      expect(find.bySemanticsLabel('--:--'), findsNothing);
      expect(find.bySemanticsLabel('Loading guidance'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'the pill is heard in its spoken words and the mark is not read',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(_unknown()));
      expect(find.bySemanticsLabel('Brightness unknown. No naked-eye verdict'),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Brightness unknown \u00b7')),
          findsNothing);
      await tester.pumpWidget(_host(_visible()));
      expect(find.bySemanticsLabel(RegExp('^(eye|clock)')), findsNothing);
      handle.dispose();
    });

    testWidgets('the card is not a live region', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(_unavailable()));
      expect(
          find.byWidgetPredicate((Widget w) =>
              w is Semantics && (w.properties.liveRegion ?? false)),
          findsNothing);
      handle.dispose();
    });
  });

  group('guidance card Retry', () {
    testWidgets(
        'a rated verdict that ignores clouds says so once and may retry',
        (WidgetTester tester) async {
      int presses = 0;
      await tester.pumpWidget(_host(_visible(
          note: 'Cloud forecast unavailable \u00b7 Clouds not included',
          spokenNote:
              'Cloud forecast unavailable. The verdict does not include clouds',
          onRetry: () => presses++)));
      expect(_pill, findsOneWidget);
      expect(find.text('Visible now'), findsOneWidget);
      expect(_retry, findsOneWidget);
      expect(
          tester
              .getSize(find.descendant(
                  of: _retry, matching: find.byType(AstrHitTarget)))
              .height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      await tester.tap(_retry);
      expect(presses, 1);
    });

    testWidgets('the Retry sits beside the pill, never inside it',
        (WidgetTester tester) async {
      // A short note: the test font draws every glyph a full em wide, so the
      // real words would wrap the Retry under the pill, which is also allowed.
      await tester.pumpWidget(_host(AstrGuidanceCard(
          state: AstrGuidanceState.unavailable,
          note: 'Unavailable',
          onRetry: () {})));
      expect(_retry, findsOneWidget);
      expect(find.descendant(of: _pill, matching: _retry), findsNothing);
      expect(tester.getSize(_retry).height,
          greaterThanOrEqualTo(AstrSize.touchTarget));
      expect(tester.getTopLeft(_retry).dx,
          greaterThan(tester.getTopRight(_pill).dx - 1));
    });

    testWidgets(
        'while it runs: the verdict cell shows the spinner, the pill reads the loading words and the Retry is gone',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_unavailable(onRetry: () {}, busy: true)));
      expect(_retry, findsNothing);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('Loading guidance'), findsOneWidget);
      expect(find.text('Guidance calculation unavailable'), findsNothing);
      expect(_pill, findsOneWidget);
    });

    testWidgets(
        'while it runs on a rated verdict: the verdict and evidence stay',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_visible(
          note: 'Cloud forecast unavailable \u00b7 Clouds not included',
          onRetry: () {},
          busy: true)));
      expect(_retry, findsNothing);
      expect(find.text('Visible now'), findsOneWidget);
      expect(find.textContaining('Magnitude 3.4'), findsOneWidget);
      expect(find.text('Loading cloud forecast'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNothing);
      expect(_pill, findsOneWidget);
    });

    testWidgets(
        'no Retry without a handler, and none for a state that cannot recover',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_unavailable()));
      expect(_retry, findsNothing);
      for (final AstrGuidanceState state in <AstrGuidanceState>[
        AstrGuidanceState.noWindow,
        AstrGuidanceState.cloudOnly,
        AstrGuidanceState.unknownBrightness,
        AstrGuidanceState.loading,
      ]) {
        await tester.pumpWidget(_host(AstrGuidanceCard(
          state: state,
          verdict: 'Word',
          note: 'Note',
          onRetry: () {},
        )));
        expect(_retry, findsNothing, reason: '$state');
      }
    });
  });

  group('guidance card narrow and large text', () {
    final List<(String, AstrGuidanceCard)> all = <(String, AstrGuidanceCard)>[
      ('loading', _loading()),
      (
        'rated',
        _visible(
            note: 'Cloud forecast unavailable \u00b7 Clouds not included',
            onRetry: () {})
      ),
      ('no window', _noWindow()),
      ('cloud only', _cloudy()),
      ('unavailable', _unavailable(onRetry: () {})),
      ('unknown brightness', _unknown()),
    ];

    for (final (double width, double scale) in <(double, double)>[
      (320, 1),
      (320, 2),
      (233, 1),
      (233, 2),
    ]) {
      testWidgets(
          'all six states stay whole at $width wide and ${scale * 100} percent text',
          (WidgetTester tester) async {
        for (final (String name, AstrGuidanceCard card) in all) {
          await tester.pumpWidget(_host(card, width: width, scale: scale));
          expect(tester.takeException(), isNull, reason: name);
          final Rect cardBox = tester.getRect(find.byType(AstrGlassCard));
          expect(cardBox.width, lessThanOrEqualTo(width + 0.01), reason: name);
          for (final Finder inner in <Finder>[
            find.descendant(of: _card, matching: find.byType(Text)),
            find.descendant(of: _card, matching: find.byType(AstrPill)),
            find.descendant(of: _card, matching: find.byType(AstrBusyAction)),
            find.descendant(of: _card, matching: find.byType(Icon)),
          ]) {
            for (final Element e in inner.evaluate()) {
              final Rect r = tester.getRect(find.byWidget(e.widget));
              expect(r.left, greaterThanOrEqualTo(cardBox.left - 0.01),
                  reason: '$name ${e.widget.runtimeType} left');
              expect(r.right, lessThanOrEqualTo(cardBox.right + 0.01),
                  reason: '$name ${e.widget.runtimeType} right');
            }
          }
          expect(find.byType(AstrPill).evaluate().length, lessThanOrEqualTo(1),
              reason: name);
        }
      });
    }

    testWidgets('the card grows taller at 200 percent text, never wider',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(_cloudy(), width: 320));
      final Size normal = tester.getSize(find.byType(AstrGlassCard));
      await tester.pumpWidget(_host(_cloudy(), width: 320, scale: 2));
      final Size large = tester.getSize(find.byType(AstrGlassCard));
      expect(large.height, greaterThan(normal.height));
      expect(large.width, normal.width);
    });

    testWidgets(
        'a long pill wraps inside the card at 233 wide and 200 percent text',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(
          const AstrGuidanceCard(
            state: AstrGuidanceState.unavailable,
            note:
                'Cloud forecast saved 3 hours ago \u00b7 Clouds may have changed',
          ),
          width: 233,
          scale: 2));
      expect(tester.takeException(), isNull);
      final Rect cardBox = tester.getRect(find.byType(AstrGlassCard));
      expect(tester.getRect(_pill).right, lessThanOrEqualTo(cardBox.right));
      expect(tester.getSize(_pill).height, greaterThan(40));
    });
  });

  // Not a check. With ASTR_CAPTURE_DIR set, the six states of the card are
  // drawn with the real fonts at 390 and 320 wide, at 100 and 200 percent text,
  // and once under the Red Mode multiply, and written as PNG files so they can
  // be looked at. They are fixtures, not a device.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures',
      skip: captureDir == null
          ? 'set ASTR_CAPTURE_DIR to write the screenshots'
          : false, () {
    final GlobalKey frame = GlobalKey();
    for (final (String name, double width, double scale, bool red)
        in <(String, double, double, bool)>[
      ('390-100', 390, 1, false),
      ('320-100', 320, 1, false),
      ('320-200', 320, 2, false),
      ('320-200-red', 320, 2, true),
      ('233-200', 233, 2, false),
    ]) {
      testWidgets('the six guidance states at $name',
          (WidgetTester tester) async {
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
          await load('Inter', <String>[
            'assets/fonts/Inter-Regular.ttf',
            'assets/fonts/Inter-SemiBold.ttf',
          ]);
          await load('packages/tabler_icons_plus/tabler-icons', <String>[
            'packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf'
          ]);
        });
        tester.view.physicalSize = Size(width, 6400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Widget cards = Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 13,
          children: <Widget>[
            _loading(),
            _visible(),
            _visible(
                mark: AstrGuidanceMark.clock,
                verdict: 'Best at 23:40',
                note: 'Cloud forecast unavailable \u00b7 Clouds not included',
                onRetry: () {}),
            _noWindow(),
            _cloudy(),
            _unavailable(onRetry: () {}),
            _unknown(),
          ],
        );
        if (red) {
          cards = ColorFiltered(
              colorFilter: ColorFilter.mode(
                  AstrColors.oxygenAirglow[500]!, BlendMode.multiply),
              child: cards);
        }
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (BuildContext context, Widget? app) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: app!),
          home: Scaffold(
              backgroundColor: AstrRoles.ink,
              body: SingleChildScrollView(
                  child: RepaintBoundary(
                      key: frame,
                      child: Container(
                          color: AstrRoles.ink,
                          padding: const EdgeInsets.all(8),
                          child: cards)))),
        ));
        await tester.pump(const Duration(milliseconds: 600));
        final RenderRepaintBoundary boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
        await tester.runAsync(() async {
          final ui.Image image = await boundary.toImage(pixelRatio: 2);
          final ByteData? bytes =
              await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(captureDir!).createSync(recursive: true);
          File('$captureDir/guidance-$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        tester.takeException();
      });
    }
  });
}
