import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'initialization_provider.g.dart';

/// RED compile stub.
enum StartupStage {
  preparing('Preparing Astr'),
  loadingSkyData('Loading sky data'),
  findingLocation('Finding your location');

  const StartupStage(this.label);
  final String label;
}

enum StartupLimitation { skyData }

const String kStartupFailureMessage = 'Astr couldn’t start. Try again.';

@immutable
class StartupState {
  const StartupState(
      {this.stage,
      this.usable = false,
      this.failed = false,
      this.limitations = const <StartupLimitation>{}});
  final StartupStage? stage;
  final bool usable;
  final bool failed;
  final Set<StartupLimitation> limitations;
  String? get status => null;
}

/// RED compile stub.
@Riverpod(keepAlive: true)
class InitializationNotifier extends _$InitializationNotifier {
  @override
  StartupState build() => const StartupState();
}
