import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Real-font widget captures for plan 10-06 (spinner shapes and the startup
// composition). Evidence only: not live-device or physical Red Mode review.
Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final RenderRepaintBoundary boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/10-06-flutter-$name.png').writeAsBytes(bytes!.buffer.asUint8List());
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

const AssetImage logo = AssetImage('assets/favicon/Icon.png');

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
    // The app bundles the Cupertino icon font through the cupertino_icons package.
    final FontLoader icons = FontLoader('packages/cupertino_icons/CupertinoIcons')
      ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'));
    await icons.load();
  });
  for (final (String name, Size size, double scale, bool red, Widget home) s in <(String, Size, double, bool, Widget)>[
    ('startup-loading-narrow', const Size(390, 844), 1, false, const AstrStartup(logo: logo, status: 'Loading sky data')),
    ('startup-loading-desktop', const Size(1200, 900), 1, false, const AstrStartup(logo: logo, status: 'Finding your location')),
    ('startup-fallback-narrow', const Size(390, 844), 1, false, const AstrStartup(logo: logo)),
    ('startup-error-narrow', const Size(390, 844), 1, false, AstrStartup(logo: logo, failure: 'Astr couldn’t start. Try again.', onRetry: () {})),
    ('startup-error-text200-short', const Size(390, 500), 2, false, AstrStartup(logo: logo, failure: 'Astr couldn’t start because the sky data on this device could not be opened. Try again.', onRetry: () {})),
    ('startup-loading-narrow-red', const Size(390, 844), 1, true, const AstrStartup(logo: logo, status: 'Loading sky data')),
    ('spinner-shapes-red', const Size(390, 200), 1, true, const Scaffold(body: Center(child: Row(mainAxisSize: MainAxisSize.min, spacing: 34, children: <Widget>[AstrSpinner(), AstrSpinner(shape: AstrSpinnerShape.star)])))),
    ('spinner-shapes', const Size(390, 200), 1, false, const Scaffold(body: Center(child: Row(mainAxisSize: MainAxisSize.min, spacing: 34, children: <Widget>[AstrSpinner(), AstrSpinner(shape: AstrSpinnerShape.star)])))),
  ]) {
    testWidgets('capture ${s.$1}', (WidgetTester tester) async {
      tester.view.physicalSize = s.$2;
      tester.view.devicePixelRatio = 1;
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(app(key, s.$3, red: s.$4, home: s.$5));
      await tester.runAsync(() async {
        await precacheImage(logo, key.currentContext!);
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (s.$3 == 2) {
        await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -2000));
        await tester.pumpAndSettle();
      }
      await capture(tester, key, s.$1);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
