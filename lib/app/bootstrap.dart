import 'dart:async';

import 'package:flutter/material.dart';

/// One piece of work that runs before the app shell can be built.
typedef BootstrapWork = FutureOr<void> Function();

/// A named bootstrap step.
class BootstrapTask {
  const BootstrapTask(this.name, this.run);

  final String name;
  final BootstrapWork run;
}

enum BootstrapPhase { idle, running, failed, ready }

/// The bootstrap's real progress.
class BootstrapState {
  const BootstrapState({
    required this.phase,
    this.failedTask,
    this.error,
    this.optionalFailures = const <String, Object>{},
  });

  final BootstrapPhase phase;
  final String? failedTask;
  final Object? error;
  final Map<String, Object> optionalFailures;
}

/// RED compile stub.
class AppBootstrap extends ChangeNotifier {
  AppBootstrap(
      {required List<BootstrapTask> required,
      List<BootstrapTask> optional = const <BootstrapTask>[]});

  BootstrapState get state =>
      const BootstrapState(phase: BootstrapPhase.idle);

  Future<void> start() async {}

  Future<void> retry() async {}
}

const String kStartupFailureMessage = 'Astr couldn’t start. Try again.';
const String kStartupPreparing = 'Preparing Astr';

/// RED compile stub.
class BootstrapHost extends StatelessWidget {
  const BootstrapHost(
      {super.key,
      required this.bootstrap,
      required this.app,
      this.logo = const AssetImage('assets/favicon/Icon.png')});

  final AppBootstrap bootstrap;
  final WidgetBuilder app;
  final ImageProvider logo;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
