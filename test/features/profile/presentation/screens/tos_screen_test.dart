import 'package:astr/core/error/failure.dart';
import 'package:fpdart/fpdart.dart';
import 'package:astr/features/profile/presentation/screens/tos_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';

void main() {
  testWidgets('consent is accepted only by the Agree action',
      (WidgetTester tester) async {
    final ConsentSpy spy = ConsentSpy();
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      tosNotifierProvider.overrideWith(() => spy),
    ], child: const MaterialApp(home: ToSScreen())));
    expect(spy.accepts, 0);
    await tester.tap(find.text('I Agree'));
    expect(spy.accepts, 1);
  });
  testWidgets('ToSScreen renders correctly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: ToSScreen(),
        ),
      ),
    );

    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.textContaining('Astr is not liable'), findsOneWidget);
    expect(find.text('I Agree'), findsOneWidget);
  });
}

class ConsentSpy extends TosNotifier {
  int accepts = 0;
  @override
  bool build() => false;
  @override
  Future<Either<Failure, void>> accept() async {
    accepts++;
    return const Right(null);
  }
}
