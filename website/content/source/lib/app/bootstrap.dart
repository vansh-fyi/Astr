import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design/astr_theme.dart';
import '../features/splash/presentation/providers/initialization_provider.dart';
import '../features/splash/presentation/splash_screen.dart';

export '../features/splash/presentation/providers/initialization_provider.dart'
    show StartupStage, StartupState, kStartupFailureMessage;

/// One piece of work that runs before the app shell can be built.
typedef BootstrapWork = FutureOr<void> Function();

/// A named bootstrap step. The name is only for diagnostics and tests.
class BootstrapTask {
  const BootstrapTask(this.name, this.run);

  final String name;
  final BootstrapWork run;
}

enum BootstrapPhase { idle, running, failed, ready }

/// The bootstrap's real progress. Nothing timed changes it.
class BootstrapState {
  const BootstrapState({
    required this.phase,
    this.failedTask,
    this.error,
    this.optionalFailures = const <String, Object>{},
  });

  final BootstrapPhase phase;

  /// The required step that stopped startup, while [phase] is failed.
  final String? failedTask;
  final Object? error;

  /// Optional steps that threw, by name. They never block startup; the
  /// failure is kept here and logged, and the app opens without them.
  final Map<String, Object> optionalFailures;

  /// The shared startup presentation of this state: Preparing Astr while
  /// required work runs, the critical failure, or usable.
  StartupState get startup => switch (phase) {
        BootstrapPhase.idle ||
        BootstrapPhase.running =>
          const StartupState(stage: StartupStage.preparing),
        BootstrapPhase.failed =>
          const StartupState(stage: StartupStage.preparing, failed: true),
        BootstrapPhase.ready => const StartupState(usable: true),
      };
}

/// Runs the work that must finish before the normal app shell exists.
///
/// Required steps (time zones, localization, storage) run in order. The
/// first one that throws stops startup in [BootstrapPhase.failed]; [retry]
/// then reruns that step and the ones after it, never a step that already
/// finished. Optional steps (orientation, display tuning, retiring old
/// background sync) start once alongside the first attempt and are not
/// awaited: a failure is recorded in [BootstrapState.optionalFailures], and a
/// step that never finishes cannot keep startup busy. Retry never reruns them.
class AppBootstrap extends ChangeNotifier {
  AppBootstrap(
      {required List<BootstrapTask> required,
      List<BootstrapTask> optional = const <BootstrapTask>[]})
      : _required = List<BootstrapTask>.unmodifiable(required),
        _optional = List<BootstrapTask>.unmodifiable(optional);

  final List<BootstrapTask> _required;
  final List<BootstrapTask> _optional;
  int _finished = 0;
  Future<void>? _attempt;
  BootstrapState _state = const BootstrapState(phase: BootstrapPhase.idle);
  final Map<String, Object> _optionalFailures = <String, Object>{};

  BootstrapState get state => _state;

  /// Starts the first attempt. Calling it again returns the same attempt.
  Future<void> start() {
    if (_attempt case final Future<void> attempt) return attempt;
    for (final BootstrapTask task in _optional) {
      unawaited(_runOptional(task));
    }
    return _attempt = _runRequired();
  }

  /// Reruns the unfinished required work after a failure. Otherwise a no-op.
  Future<void> retry() {
    if (_state.phase != BootstrapPhase.failed) {
      return _attempt ?? Future<void>.value();
    }
    return _attempt = _runRequired();
  }

  Future<void> _runRequired() async {
    _set(BootstrapPhase.running);
    while (_finished < _required.length) {
      final BootstrapTask task = _required[_finished];
      try {
        await task.run();
      } catch (error, stack) {
        debugPrint('[AppBootstrap] Required step "${task.name}" failed: $error');
        if (kDebugMode) debugPrint('$stack');
        _set(BootstrapPhase.failed, failedTask: task.name, error: error);
        return;
      }
      _finished++;
    }
    _set(BootstrapPhase.ready);
  }

  Future<void> _runOptional(BootstrapTask task) async {
    try {
      await task.run();
    } catch (error) {
      debugPrint('[AppBootstrap] Optional step "${task.name}" failed: $error');
      _optionalFailures[task.name] = error;
      _set(_state.phase, failedTask: _state.failedTask, error: _state.error);
    }
  }

  void _set(BootstrapPhase phase, {String? failedTask, Object? error}) {
    _state = BootstrapState(
      phase: phase,
      failedTask: failedTask,
      error: error,
      optionalFailures: Map<String, Object>.unmodifiable(_optionalFailures),
    );
    notifyListeners();
  }
}

/// The recovery surface for the work that must finish before the app shell.
///
/// While [bootstrap] runs it draws the startup route's [SplashScreen] with
/// Preparing Astr; a required failure replaces that with the shared
/// error status and Retry. It needs no storage, localization or provider
/// scope, only the bundled logo and fonts. Once the bootstrap is ready it
/// builds [app] once and keeps that instance; if the bootstrap is already
/// ready on the first build, no startup frame is drawn here at all.
class BootstrapHost extends StatefulWidget {
  const BootstrapHost(
      {super.key,
      required this.bootstrap,
      required this.app,
      this.logo = const AssetImage('assets/icons/astr/astr-mark.png')});

  final AppBootstrap bootstrap;
  final WidgetBuilder app;

  /// The actual app icon, as the launcher uses it.
  final ImageProvider logo;

  @override
  State<BootstrapHost> createState() => _BootstrapHostState();
}

class _BootstrapHostState extends State<BootstrapHost> {
  Widget? _app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.bootstrap,
        builder: (BuildContext context, _) {
          final BootstrapState state = widget.bootstrap.state;
          if (_app != null || state.phase == BootstrapPhase.ready) {
            return _app ??= widget.app(context);
          }
          return MaterialApp(
            title: 'Astr',
            theme: AstrTheme.dark,
            darkTheme: AstrTheme.dark,
            themeMode: ThemeMode.dark,
            debugShowCheckedModeBanner: false,
            home: SplashScreen(
              state: state.startup,
              logo: widget.logo,
              onRetry: widget.bootstrap.retry,
            ),
          );
        },
      );
}
