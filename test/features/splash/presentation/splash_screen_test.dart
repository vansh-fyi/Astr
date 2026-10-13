import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  testWidgets('splash draws the existing logo at the compound token size',
      (WidgetTester tester) async {
    await tester.pumpWidget(
        MaterialApp(home: SplashScreen(onInitializationComplete: () {})));
    expect(find.byType(AstrScreen), findsOneWidget);
    final LottieBuilder logo = tester.widget(find.byType(LottieBuilder));
    expect(logo.width, AstrSpace.f144 + AstrSpace.f89);
    expect(logo.height, logo.width);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
