// The startup sequence's session flag (G-10-1): false until the exit fade has
// ended, set once by finish(), and never reset, so a later redirect, rebuild
// or return cannot replay the sequence.
import 'package:astr/features/splash/presentation/providers/startup_intro_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts false, finish() sets it, and it stays set', () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(startupIntroProvider), isFalse);

    container.read(startupIntroProvider.notifier).finish();
    expect(container.read(startupIntroProvider), isTrue);

    // A second call changes nothing.
    container.read(startupIntroProvider.notifier).finish();
    expect(container.read(startupIntroProvider), isTrue);
  });

  test('is kept alive for the session even with no listener', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(startupIntroProvider.notifier).finish();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(startupIntroProvider), isTrue);
  });
}
