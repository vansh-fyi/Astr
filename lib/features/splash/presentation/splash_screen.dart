import 'package:flutter/material.dart';

import 'providers/initialization_provider.dart';

/// RED compile stub.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.state, this.onRetry});
  final StartupState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
