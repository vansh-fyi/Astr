import 'package:flutter/material.dart';

import '../../../core/design/astr_screen.dart';
import 'providers/initialization_provider.dart';

/// The startup route (S1, D-12–D-14): the shared [AstrStartup] drawn from
/// actual [StartupState].
///
/// It names only the stage really running, or nothing, and a critical
/// failure replaces the star with the shared error status; Retry appears only
/// when [onRetry] can recover it. It owns no timer or animation callback:
/// whoever owns [state] decides when startup ends, and the screen can be
/// removed mid-fade. The bootstrap host draws the same screen before the app
/// shell exists.
class SplashScreen extends StatelessWidget {
  const SplashScreen(
      {super.key,
      required this.state,
      this.onRetry,
      this.logo = const AssetImage('assets/favicon/Icon.png')});

  final StartupState state;
  final VoidCallback? onRetry;

  /// The actual app icon, as the launcher uses it.
  final ImageProvider logo;

  @override
  Widget build(BuildContext context) => AstrStartup(
        logo: logo,
        status: state.status,
        failure: state.failed ? kStartupFailureMessage : null,
        onRetry: state.failed ? onRetry : null,
      );
}
