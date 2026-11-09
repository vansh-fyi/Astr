import 'package:flutter/material.dart';

import '../../../core/design/astr_screen.dart';
import 'providers/initialization_provider.dart';

/// The startup route (S1, D-12–D-14): the shared [AstrStartup] drawn from
/// actual [StartupState].
///
/// It names only the stage really running, or nothing, and a critical
/// failure replaces the star with the shared error status; Retry appears only
/// when [onRetry] can recover it. It owns no timer: whoever owns [state]
/// decides when the app is usable. The startup route passes [ready] (the
/// state's `usable`) and an [onFinished] that records the finished sequence, so
/// the exit starts only once the sequence has run and the app is usable. The
/// bootstrap host draws the same screen before the app shell exists and passes
/// neither, so there it plays and holds.
class SplashScreen extends StatelessWidget {
  const SplashScreen(
      {super.key,
      required this.state,
      this.onRetry,
      this.ready = false,
      this.onFinished,
      this.logo = const AssetImage('assets/icons/astr/astr-mark.png')});

  final StartupState state;
  final VoidCallback? onRetry;

  /// The app is usable; the exit may begin once the sequence has run.
  final bool ready;

  /// Called once when the exit fade has ended.
  final VoidCallback? onFinished;

  /// The actual app icon, as the launcher uses it.
  final ImageProvider logo;

  @override
  Widget build(BuildContext context) => AstrStartup(
        logo: logo,
        status: state.status,
        failure: state.failed ? kStartupFailureMessage : null,
        onRetry: state.failed ? onRetry : null,
        ready: ready,
        onFinished: onFinished,
      );
}
