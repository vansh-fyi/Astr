import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../providers/home_facts_provider.dart';

/// Home's moon card: maps the calculated moon phase to the documented
/// [AstrMoonCard]. The phase is keyed by the selected hour only
/// (`moonPhaseStateProvider`), so a new place keeps it and a new date shows
/// loading at once. While it is calculated or after it failed, no moon is
/// drawn. Not pressable: cards cannot glow; Moon details open from highlights
/// and Objects.
///
/// The phase is geocentric, so it never waits for the place's typed rise and
/// set times or its observer height: an unsupported, indeterminate or failed
/// day of Moon events leaves the phase in place, and the Moon's events are
/// the conditions card's and the celestial sheet's (D-01 to D-03, D-10). When
/// the phase itself is missing the card says why in its own pill: "Moon phase
/// not supported for this date" for a date outside the qualified range, with
/// no Retry, and "Moon phase unavailable" for a failure. Only a failure that a
/// new attempt can fix, such as a kernel that could not be read, offers a
/// Retry; it reruns the same hour's phase, busy and disabled until the reply,
/// and the moon replaces the pill quietly.
class MoonMiniCard extends ConsumerWidget {
  const MoonMiniCard({super.key, required this.moon});

  final CurrentInput<MoonPhaseInfo> moon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoonPhaseInfo? phase = moon.value;
    if (phase == null) {
      if (moon.isLoading) return const AstrMoonCard(angle: 0, state: AstrDataState.loading);
      // A same-key Retry keeps the settled failure and its pill; the reload
      // is the busy state, so the Retry stays in place, disabled, until the
      // reply.
      final bool retryable = phaseRetryable(moon);
      return AstrMoonCard(
        angle: 0,
        state: AstrDataState.unavailable,
        note: phaseNote(moon),
        onRetry: retryable ? () => retryPhase(ref) : null,
        retryBusy: retryable && ref.watch(moonPhaseResultProvider).isLoading,
      );
    }
    return AstrMoonCard(angle: phase.phaseAngle, illumination: phase.illumination);
  }

  /// Why the phase is missing, in the card's pill: a date outside the
  /// qualified range (D-03, D-12) is not supported; anything else is
  /// unavailable. The phase never needs a verified observer height.
  static String phaseNote(CurrentInput<MoonPhaseInfo> moon) => moon.error is AstroDateUnsupportedFailure
      ? 'Moon phase not supported for this date'
      : 'Moon phase unavailable';

  /// Whether the phase can be retried: its calculation failed in a way a new
  /// attempt can fix (T-11-09). An unsupported date, a calculation that would
  /// fail the same way again and an exception that escaped the engine are
  /// never retried.
  static bool phaseRetryable(CurrentInput<MoonPhaseInfo> moon) {
    final Object? error = moon.error;
    return error is AstroCalculationFailure && error.recoverable;
  }

  /// One local Retry: the same hour's phase runs again, and only it. A press
  /// while the phase reloads does nothing.
  static void retryPhase(WidgetRef ref) {
    if (ref.read(moonPhaseResultProvider).isLoading) return;
    ref.invalidate(moonPhaseResultProvider);
  }
}
