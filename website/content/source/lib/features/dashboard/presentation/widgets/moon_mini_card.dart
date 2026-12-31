import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../providers/home_facts_provider.dart';
import 'celestial_detail_sheet.dart';

/// Home's moon card: maps the calculated moon phase to the documented
/// [AstrMoonCard]. The phase is keyed by the selected hour only
/// (`moonPhaseStateProvider`), so a new place keeps it and a new date shows
/// loading at once. While it is calculated or after it failed, no moon is
/// drawn. A press opens the Moon's [CelestialDetailSheet], as its highlight did.
///
/// The phase is geocentric, so it never waits for the place's typed rise and
/// set times or its observer height: an unsupported, indeterminate or failed
/// day of Moon events leaves the phase in place, and the Moon's events are
/// the conditions card's and the celestial sheet's (D-01 to D-03, D-10). While
/// the phase is calculated the card pulses a decorative crescent beside its
/// spinner and says Loading… on the name's line. When the phase itself is missing the card dims the new moon and
/// says why in its pill, in short words heard in full: "Not supported" ("Moon
/// phase not supported for this date") for a date outside the qualified
/// range, with no Retry, and "Not available" ("Moon phase not available") for
/// a failure. Only a failure that a new attempt can fix, such as a kernel that
/// could not be read, offers a Retry on the dimmed moon; it reruns the same
/// hour's phase, busy and disabled until the reply, and the moon replaces the
/// pill quietly. Home's pull-to-refresh reruns the phase only when it
/// re-acquires a current or last-known place, never for a chosen place, so the
/// card keeps its own Retry.
class MoonMiniCard extends ConsumerWidget {
  const MoonMiniCard({super.key, required this.moon});

  final CurrentInput<MoonPhaseInfo> moon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoonPhaseInfo? phase = moon.value;
    if (phase == null) {
      if (moon.isLoading) {
        return AstrMoonCard(angle: 0, state: AstrDataState.loading, onPressed: () => _open(context, null));
      }
      // A same-key Retry keeps the settled failure and its pill; the reload
      // is the busy state, so the Retry stays in place, disabled, until the
      // reply.
      final bool retryable = phaseRetryable(moon);
      final ({String note, String spoken}) why = phaseNote(moon);
      return AstrMoonCard(
        angle: 0,
        state: AstrDataState.unavailable,
        note: why.note,
        spoken: why.spoken,
        onRetry: retryable ? () => retryPhase(ref) : null,
        retryBusy: retryable && ref.watch(moonPhaseResultProvider).isLoading,
        onPressed: () => _open(context, null),
      );
    }
    return AstrMoonCard(
        angle: phase.phaseAngle, illumination: phase.illumination, onPressed: () => _open(context, phase));
  }

  /// The Moon's sheet, under its phase name when that is known.
  static void _open(BuildContext context, MoonPhaseInfo? phase) => unawaited(showAstrSheet<void>(
      context: context,
      builder: (_) => CelestialDetailSheet(
          objectId: CelestialBody.moon.name,
          title: CelestialBody.moon.displayName,
          showTrivia: false,
          subtitle: phase == null ? null : AstrMoonCard.phase(phase.phaseAngle).label)));

  /// Why the phase is missing, in the card's pill: short words, and what a
  /// screen reader hears in full. A date outside the qualified range (D-03,
  /// D-12) is not supported; anything else is not available. The phase never
  /// needs a verified observer height.
  static ({String note, String spoken}) phaseNote(CurrentInput<MoonPhaseInfo> moon) =>
      moon.error is AstroDateUnsupportedFailure
          ? (note: 'Not supported', spoken: 'Moon phase not supported for this date')
          : (note: 'Not available', spoken: 'Moon phase not available');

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
