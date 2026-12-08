import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Real-font widget captures for plan 10-03 (shared dialog and toast). Evidence
// only: these renders are not live-device or physical Red Mode review.
Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final RenderRepaintBoundary boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/10-03-flutter-$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  }).timeout(const Duration(seconds: 30));
}

Widget app(GlobalKey key, double scale, {bool red = false, required Widget home}) => RepaintBoundary(
    key: key,
    child: MaterialApp(
        theme: AstrTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: RedModeOverlay(enabled: red, child: child!)),
        home: home));

void main() {
  setUpAll(() async {
    for (final MapEntry<String, String> entry in <String, String>{
      'Satoshi': 'assets/fonts/Satoshi-Medium.ttf',
      'Inter': 'assets/fonts/Inter-Regular.ttf',
    }.entries) {
      final FontLoader loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
      await loader.load();
    }
    final FontLoader bold = FontLoader('Satoshi')..addFont(rootBundle.load('assets/fonts/Satoshi-Bold.ttf'));
    await bold.load();
  });
  for (final (String name, Size size, double scale, bool red) s in <(String, Size, double, bool)>[
    ('dialog-desktop', const Size(1200, 900), 1, false),
    ('dialog-narrow', const Size(390, 844), 1, false),
    ('dialog-text200-short', const Size(390, 600), 2, false),
    ('dialog-narrow-red', const Size(390, 844), 1, true),
  ]) {
    testWidgets('capture ${s.$1}', (WidgetTester tester) async {
      tester.view.physicalSize = s.$2;
      tester.view.devicePixelRatio = 1;
      final GlobalKey key = GlobalKey();
      late BuildContext context;
      await tester.pumpWidget(app(key, s.$3, red: s.$4, home: Scaffold(body: Builder(builder: (BuildContext c) {
        context = c;
        return const Center(child: Text('Recovery region'));
      }))));
      unawaited(showAstrDialogResult(
          context: context,
          title: 'Location services are off',
          message: 'Turn on location services in your device settings to use your current location. You can also choose a place manually.',
          confirmLabel: 'Understood',
          cancelLabel: 'Ignore'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (s.$3 == 2) {
        await tester.ensureVisible(find.text('Understood'));
        await tester.pumpAndSettle();
      }
      await capture(tester, key, s.$1);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
  for (final (String name, double scale, bool red) s in <(String, double, bool)>[
    ('toast-narrow-error-long', 1, false),
    ('toast-text200-error-long', 2, false),
    ('toast-narrow-red-error-long', 1, true),
  ]) {
    testWidgets('capture ${s.$1}', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      final GlobalKey key = GlobalKey();
      late BuildContext context;
      await tester.pumpWidget(app(key, s.$2, red: s.$3, home: Scaffold(body: Builder(builder: (BuildContext c) {
        context = c;
        return const Center(child: Text('Saved places'));
      }))));
      showAstrToast(context, 'This place could not be saved because the device storage is full. Free some space and try again.',
          kind: AstrToastKind.error, duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, key, s.$1);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
