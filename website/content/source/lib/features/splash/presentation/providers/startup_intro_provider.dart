import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the startup sequence has finished in this session (G-10-1).
///
/// The startup route sets it when `AstrStartup` calls `onFinished`, that is
/// when the exit fade has ended (or on the next frame under reduced motion).
/// The router leaves the startup route only when the app is usable and this is
/// true. It is set once and never reset, so a later redirect, rebuild or return
/// to the startup path never replays the sequence. A plain notifier provider
/// stays alive for the whole session.
class StartupIntroNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Marks the sequence finished for the rest of the session.
  void finish() => state = true;
}

final NotifierProvider<StartupIntroNotifier, bool> startupIntroProvider =
    NotifierProvider<StartupIntroNotifier, bool>(StartupIntroNotifier.new);
