import 'package:flutter/material.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';

/// Home's moon card: maps the calculated moon phase to the documented
/// [AstrMoonCard]. The phase is keyed by the selected hour only
/// (`moonPhaseStateProvider`), so a new place keeps it and a new date shows
/// loading at once. While it is calculated or after it failed, no moon is
/// drawn. Not pressable: cards cannot glow; Moon details open from highlights
/// and Objects.
class MoonMiniCard extends StatelessWidget {
  const MoonMiniCard({super.key, required this.moon});

  final CurrentInput<MoonPhaseInfo> moon;

  @override
  Widget build(BuildContext context) {
    final MoonPhaseInfo? phase = moon.value;
    if (phase == null) {
      return AstrMoonCard(
        angle: 0,
        state: moon.isLoading ? AstrDataState.loading : AstrDataState.unavailable,
        note: moon.isLoading ? null : 'Moon position unavailable',
      );
    }
    return AstrMoonCard(angle: phase.phaseAngle, illumination: phase.illumination);
  }
}
