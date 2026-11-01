import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// RED seam: mounts its child only; no reminder is presented yet.
class GpsRecoveryHost extends ConsumerStatefulWidget {
  const GpsRecoveryHost({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<GpsRecoveryHost> createState() => _GpsRecoveryHostState();
}

class _GpsRecoveryHostState extends ConsumerState<GpsRecoveryHost> {
  @override
  Widget build(BuildContext context) => widget.child;
}
